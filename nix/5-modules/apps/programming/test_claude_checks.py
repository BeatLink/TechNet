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
        self.environment = {**os.environ, "XDG_RUNTIME_DIR": str(self.folder), "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null"}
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

    def test_malformed_input_is_silent(self):
        for text in ("", "not JSON", "[]", '{"hook_event_name": "Stop", "session_id": "../escape"}'):
            self.assertIsNone(self.run_script(text))


if __name__ == "__main__":
    unittest.main()
