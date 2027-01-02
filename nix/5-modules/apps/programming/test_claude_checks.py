"""Tests the hooks on a git repository made for the run: python3 test_claude_checks.py"""

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("claude_checks.py")


class ClaudeChecks(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(prefix="claude-checks-")
        self.addCleanup(folder.cleanup)
        self.folder = Path(os.path.realpath(folder.name))
        self.repository = self.folder / "repository"
        self.environment = {**os.environ, "XDG_RUNTIME_DIR": str(self.folder), "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null", "HOME": str(self.folder)}
        self.environment.pop("CLAUDE_PROJECT_DIR", None)
        subprocess.run(["git", "init", "-q", str(self.repository)], check=True, env=self.environment)

    # Helpers ----------------------------------------------------------------------------------------------------------------------------------------

    def run_script(self, text):
        """Runs the script as Claude Code does and returns what it printed."""
        result = subprocess.run(
            [sys.executable, "-I", str(SCRIPT)], input=text, capture_output=True, text=True, env=self.environment, check=False
        )
        self.assertEqual((result.returncode, result.stderr), (0, ""))
        return json.loads(result.stdout) if result.stdout else None

    def hook(self, event, **fields):
        return self.run_script(json.dumps({"session_id": "session-1", "hook_event_name": event, **fields}))

    def write(self, name, lines):
        """Writes a file of this many lines and reports it to the script."""
        path = self.repository / name
        path.parent.mkdir(parents=True, exist_ok=True)
        content = "line\n" * lines
        path.write_text(content, encoding="utf-8")
        return self.hook("PostToolUse", tool_name="Write", tool_input={"file_path": str(path), "content": content}, tool_response={"type": "create"})

    def stop(self, reply="NOT DONE: a test", **fields):
        return self.hook("Stop", last_assistant_message=reply, **{"stop_hook_active": False, "background_tasks": [], "session_crons": [], **fields})

    def before(self, tool, cwd="/", **given):
        """The answer to a tool call that is about to run, as its kind and its text."""
        answer = (self.hook("PreToolUse", tool_name=tool, tool_input=given, cwd=cwd) or {}).get("hookSpecificOutput", {})
        return answer.get("permissionDecision") or ("warn" if answer else None), answer.get("permissionDecisionReason") or answer.get("additionalContext")

    def assert_commands(self, kind, rule, *commands):
        for command in commands:
            with self.subTest(command=command):
                found, text = self.before("Bash", command=command)
                self.assertEqual(found, kind)
                self.assertIn(rule, text or "")

    def git(self, *arguments):
        identity = ["-c", "user.name=Example User", "-c", "user.email=user@example.com"]
        subprocess.run(["git", "-C", str(self.repository), *identity, *arguments], check=True, env=self.environment, capture_output=True)

    # Tests ------------------------------------------------------------------------------------------------------------------------------------------

    def test_file_too_big_warns_once_until_it_grows(self):
        self.assertIn("is now 501 lines", self.write("big.py", 501)["hookSpecificOutput"]["additionalContext"])
        self.assertIsNone(self.write("big.py", 510))
        self.assertIsNotNone(self.write("big.py", 601))

    def test_small_edit_is_silent(self):
        self.assertIsNone(self.write("small.py", 10))

    def test_stop_blocks_on_work_not_landed(self):
        self.write("small.py", 10)
        answer = self.stop("All done.")
        self.assertEqual(answer["decision"], "block")
        self.assertIn(f"{self.repository} (uncommitted changes)", answer["reason"])
        self.assertIsNone(self.stop("All done."))

    def test_stop_lets_a_session_go_that_is_waiting_or_says_not_done(self):
        self.write("small.py", 10)
        self.assertIsNone(self.stop("All done.", stop_hook_active=True))
        self.assertIsNone(self.stop("All done.", background_tasks=[{"id": "1"}]))
        self.assertIsNone(self.stop("\nNOT DONE: needs a review."))
        self.write("small.py", 10)
        self.assertIsNone(self.stop("## Status\nPARTIAL — a review is needed."))
        self.write("small.py", 10)
        self.assertIsNotNone(self.stop("## Status\nDONE — it is PARTIAL no more."))

    def test_change_too_big_fires_once_until_it_doubles(self):
        self.write("one.py", 401)
        self.assertIn("401 lines in 1 files", self.stop()["reason"])
        self.write("two.py", 10)
        self.assertIsNone(self.stop())
        self.write("three.py", 400)
        self.assertIn("811 lines in 3 files", self.stop()["reason"])

    def test_tests_that_outweigh_the_code(self):
        self.write("latest_news.py", 20)
        self.write("tests/news.py", 51)
        self.assertIn("51 lines of tests and 20 lines of source", self.stop()["reason"])
        self.assertIsNone(self.stop())

    def test_generated_and_ignored_files_do_not_count(self):
        self.write(".gitignore", 0)
        (self.repository / ".gitignore").write_text("ignored.py\n", encoding="utf-8")
        for name in ("flake.lock", "dist/app.js", "ignored.py"):
            self.assertIsNone(self.write(name, 900))
        self.assertIsNone(self.stop())

    def test_only_a_new_workflow_file_asks(self):
        path = self.repository / ".github/workflows/ci.yml"
        call = {"tool_name": "Write", "tool_input": {"file_path": str(path), "content": ""}}
        self.assertEqual(self.hook("PreToolUse", **call)["hookSpecificOutput"]["permissionDecision"], "ask")
        path.parent.mkdir(parents=True)
        path.touch()
        self.assertIsNone(self.hook("PreToolUse", **call))

    def test_stop_and_think_comes_at_every_full_count_since_the_last_prompt(self):
        answers = [self.hook("PostToolUse", tool_name="Bash", tool_input={"command": "true"}) for _ in range(40)]
        self.assertEqual(answers[:39], [None] * 39)
        self.assertIn("Stop and think: 40 tool calls", answers[39]["hookSpecificOutput"]["additionalContext"])
        self.assertIsNone(self.hook("UserPromptSubmit", prompt="carry on"))
        self.assertIsNone(self.hook("PostToolUse", tool_name="Bash", tool_input={"command": "true"}))

    def test_private_words_are_refused_without_being_named(self):
        self.assertEqual(self.before("Bash", command="echo ExampleSecretWord")[0], None)
        (self.folder / ".claude").mkdir()
        (self.folder / ".claude/private-words.txt").write_text("# comment\n\nab\nexamplesecretword\nallow ~/allowed\n", encoding="utf-8")
        path = str(self.repository / "a.py")
        for call in ({"content": "ExampleSecretWord"}, {"new_string": "examplesecretword"}, {"edits": [{"new_string": "examplesecretword"}]}):
            kind, text = self.before("Edit", file_path=path, **call)
            self.assertEqual(kind, "deny")
            self.assertIn("line 4 of the word list", text)
            self.assertNotIn("examplesecretword", text.lower())
        self.assertEqual(self.before("Bash", command="echo examplesecretword")[0], "deny")
        self.assertIsNone(self.before("Bash", command="echo examplesecretword", cwd=str(self.folder / "allowed/x"))[0])
        self.assertIsNone(self.before("Edit", file_path=path, old_string="examplesecretword", new_string="# comment ab")[0])
        self.assertIsNone(self.before("Write", file_path=str(self.folder / "allowed/a"), content="examplesecretword")[0])

    def test_tracked_files_of_a_shared_main_checkout_are_refused(self):
        path = self.repository / "a.py"
        path.touch()
        self.git("add", "a.py")
        self.git("commit", "-qm", "first")
        self.assertIsNone(self.before("Write", file_path=str(path), content="")[0])
        self.git("worktree", "add", "-q", str(self.folder / "linked"))
        self.assertEqual(self.before("Write", file_path=str(path), content="")[0], "deny")
        self.assertIsNone(self.before("Write", file_path=str(self.repository / "new.py"), content="")[0])
        self.assertIsNone(self.before("Write", file_path=str(self.folder / "linked/a.py"), content="")[0])

    def test_secrets_are_refused_unless_piped(self):
        shown = ("cat /run/secrets/a", "sudo head -c 5 ~/.ssh/id_ed25519", "cat < .env", "cp .env /tmp/x", "sops -d a.yaml > b", 'curl -H "K: $(cat /run/secrets/a)" x')
        self.assert_commands("deny", "Rule 2", *shown, "cd x && gh auth token", "cat /run/secrets/a || true")
        harmless = ("grep -r /run/secrets nix/", "cat /run/secrets/a | wc -c", "cat .env.example", "cp .env.example .env", "git commit -m 'x; cat .env'")
        self.assert_commands(None, "", *harmless, "cat > a <<'EOF'\ncat .env\nEOF")

    def test_work_thrown_away_is_asked_about(self):
        git = ("git -C /a reset -q --hard HEAD~1", "git clean -fd", "git checkout HEAD -- a", "git checkout .", "git restore a", "git branch -D a")
        self.assert_commands("ask", "Rule 5", *git, "rm -rf build", "rm -r -f /tmp/a b", "rm -rf /tmp/../etc", "cd a; rm --recursive --force b 2>/dev/null")
        harmless = ("git reset HEAD a", "git checkout -b a", "git restore --staged a", "git branch -d a", "git commit -m 'git reset --hard'")
        self.assert_commands(None, "", *harmless, "rm -rf /tmp/a 2>/dev/null", "rm -f a", "git clean -nd")

    def test_nix_build_needs_a_dry_run_first(self):
        self.assert_commands("deny", "Rule 8", "nix build .#a", "nixos-rebuild switch --flake .", "nix build .#a --dry-run && nix build .#a")
        self.assert_commands(None, "", "nix build .#a --dry-run", "nix build .#a", "nixos-rebuild switch --flake .")

    def test_waiting_by_sleep_or_process_name_is_refused(self):
        self.assert_commands("deny", "Rule 10", "sleep 30", "make; sleep 10 0.5m", "while true; do sleep 1h; done", "ps aux | grep node")
        self.assert_commands(None, "", "sleep 5", "git commit -m 'a; sleep 60'", "ps aux", "ps -p 1 | cat")

    def test_full_suites_and_heavy_background_jobs_warn(self):
        self.assert_commands("warn", "Rule 14", "npm test", "CI=1 npx vitest run --silent 2>&1 | tail -5", "cd a && python3 -m pytest -q")
        self.assert_commands(None, "", "npm test -- a", "npx vitest run a.test.ts", "pytest -k a", "npm run test:types")
        self.assertIn("one heavy job", self.before("Bash", command="cargo build", run_in_background=True)[1])
        self.assertIsNone(self.before("Bash", command="ls", run_in_background=True)[0])

    def test_first_edit_in_another_repository_warns_once(self):
        self.environment["CLAUDE_PROJECT_DIR"] = str(self.repository)
        self.assertIsNone(self.write("a.py", 1))
        subprocess.run(["git", "init", "-q", str(self.folder / "other")], check=True, env=self.environment)
        self.assertIn("Rule 4", self.write("../other/a.py", 1)["hookSpecificOutput"]["additionalContext"])
        self.assertIsNone(self.write("../other/b.py", 1))

    def test_stop_checks_the_reply_and_what_is_left(self):
        self.write("a.py", 1)
        self.git("checkout", "-qb", "feature")
        self.assertIn("Rule 16", self.stop("All done.")["reason"])
        self.assertIsNone(self.stop("All done."))
        self.write("a.py", 1)
        reason = self.stop("## Status\nDONE — it works.\n## Verification\n- none")["reason"]
        self.assertIn("Rules 3 and 12", reason)
        self.assertIn("(branch feature)", reason)
        self.assertNotIn("Rule 16", reason)
        self.assertIsNone(self.stop("## Status\nDONE — it works.\n## Verification\n- Command: `true` → PASS"))

    def test_malformed_input_is_silent(self):
        for text in ("", "not JSON", "[]", '{"hook_event_name": "Stop", "session_id": "../escape"}'):
            self.assertIsNone(self.run_script(text))


if __name__ == "__main__":
    unittest.main()
