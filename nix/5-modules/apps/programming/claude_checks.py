"""Claude Code hooks for the owner's rules: reads one hook call as JSON on stdin and prints Claude Code's JSON answer, or nothing.

Before an edit it refuses private words and tracked files of a shared main checkout, and asks about a new workflow file. Before a shell command it refuses private words, secrets on the terminal, a Nix build without a
dry run and waiting by sleep or process name, asks before work is thrown away, and warns of a heavy job in the background and of a full test suite. After an edit it warns of a file too big and of the first edit in
another repository; after many tool calls on one message it tells the session to stop and think. At a stop it blocks once for a change too big, for tests that outweigh the code, for work not landed, for a reply without
the owner's format or evidence, and for a worktree or branch left behind.

The command checks read the usual spellings only and are no security boundary. An error is always silent, so that a broken check never holds up a session.
"""

import difflib
import fcntl
import json
import os
import re
import stat
import subprocess
import sys
from fnmatch import fnmatch
from pathlib import Path, PurePosixPath
from typing import NamedTuple

FILE_LINES = 500  # Lines in one file
CHANGE_LINES = 400  # Lines a session changes, source and tests together
CHANGE_FILES = 15  # Files a session changes
TEST_FLOOR = 50  # Changed test lines below which the tests are not weighed against the code
FILE_WARNING_STEP = 100  # Lines a file grows by before it is warned of again
THINK_EVERY = 40  # Tool calls since the owner's last message before the session is told to stop and think
SLEEP_SECONDS = 30  # Seconds of sleep in one command that count as waiting for a job
GIT_TIMEOUT_IN_SECONDS = 5

# One private word or phrase per line; "#" starts a comment, and "allow <path>" names a folder that is not checked
WORD_LIST = "~/.claude/private-words.txt"
WORD_LENGTH = 3  # Letters below which a word on the list is ignored

GENERATED_NAMES = ("package-lock.json", "*.lock", "*.min.js", "*.svg", "*.snap")
GENERATED_FOLDERS = {"node_modules", "dist"}
TEST_FOLDERS = {"test", "tests", "__tests__"}
TEST_NAMES = ("*.test.*", "*.spec.*", "*_test.*", "test_*")
EDIT_TOOLS = {"Edit", "Write", "MultiEdit", "NotebookEdit"}
WORKFLOW_PATH = re.compile(r"(^|/)\.github/workflows/")

# The owner's reply format has a "## Status" section of DONE, PARTIAL or BLOCKED
NOT_DONE = re.compile(r"\A\s*NOT DONE:|^#+ *Status\s+\W*(PARTIAL|BLOCKED)\b", re.MULTILINE)
DONE = re.compile(r"^#+ *Status\s+\W*DONE\b", re.MULTILINE)
FORMATTED = re.compile(r"\A\s*NOT DONE:|^#+ *Status\b", re.MULTILINE)
EVIDENCE = re.compile(r"^#+ *Verification\b.*Command:", re.MULTILINE | re.DOTALL)
LAST_BLOCK = "A stop after this one will not be blocked."
NO_WAY_AROUND = "Do not get it done another way; report it."  # Rule 6

# Shell commands
HEREDOC = re.compile(r"(?<!<)<<-?[ \t]*(['\"]?)(\w+)\1([^\n]*)\n(?:.*?\n)?[ \t]*\2(?=\s|\)|\Z)", re.DOTALL)
SHELL_WORD = r"""(?:\\.|'[^']*'|"(?:\\.|[^"\\])*"|[^\s;|&()<>'"\\])+"""
TOKEN = re.compile(
    rf"(?P<comment>\#[^\n]*)|(?P<redirect>(?:\d*|&)(?:>>|>\||>|<<<|<<-?|<)&?[ \t]*{SHELL_WORD})"
    rf"|(?P<operator>&&|\|\||\|&?|[;&\n()])|(?P<word>{SHELL_WORD})",
    re.DOTALL,
)
ASSIGNMENT = re.compile(r"\w+\+?=")
WRAPPERS = {"sudo", "env", "nohup", "exec", "command", "time", "timeout", "xargs", "if", "then", "elif", "else", "while", "until", "do", "!", "{"}
READERS = {"cat", "head", "tail", "less", "more", "bat", "xxd", "od", "strings", "base64", "cp", "source", "."}
SECRET_PATH = re.compile(
    r"/run/(secrets(\.d)?|agenix|credentials)(/|$)|/var/lib/sops-nix(/|$)|/etc/ssh/ssh_host_[^/]*_key$|/etc/wireguard(/|$)"
    r"|\.ssh/id_[^/]*(?<!\.pub)$|\.config/sops/age(/|$)"
    r"|\.gnupg/private-keys-v1\.d(/|$)|\.password-store(/|$)|\.local/share/keyrings(/|$)|\.claude/\.credentials\.json$|\.aws/credentials$|\.config/gh/hosts\.yml$"
    r"|(^|/)\.(claude\.json|netrc|git-credentials|env)$"
)
DECRYPT = re.compile(r"(sops|age|gpg2?) (.* )?(-d|--decrypt)( |$)|sops decrypt( |$)|pass show( |$)|gh auth token( |$)")
NIX_BUILD = re.compile(r"nix (-.* )?build( |$)|nixos-rebuild (.* )?(switch|boot|test|build)( |$)")
NIX_DRY_RUN = re.compile(r"(nix (-.* )?build|nix-build|nixos-rebuild) (.* )?--dry-run( |$)|nixos-rebuild (.* )?dry-(build|activate)( |$)")
HEAVY = re.compile(
    r"(nix (-.* )?build|nix-build|nixos-rebuild|npm run build|npm (run )?test|npx (vitest|playwright)|pytest|python3? -m pytest"
    r"|cargo (build|test)|gradlew?|emulator|ollama run)( |$)"
)
FULL_SUITE = re.compile(r"(npm (run )?test|npx vitest( run)?|pytest|python3? -m pytest)(?= |$)")
SLEEP_TIME = re.compile(r"(\d+\.?\d*|\.\d+)([smhd]?)")
SECONDS = {"": 1, "s": 1, "m": 60, "h": 3600, "d": 86400}


# State ##############################################################################################################################################


def state_path(session):
    """Where a session's state is kept, in a folder that only this user can open."""
    if not re.fullmatch(r"[A-Za-z0-9_-]+", session):
        raise ValueError
    runtime = os.environ.get("XDG_RUNTIME_DIR")
    folder = Path(runtime, "claude-checks") if runtime else Path(f"/tmp/claude-checks-{os.getuid()}")
    folder.mkdir(mode=0o700, exist_ok=True)
    details = folder.lstat()
    # Anyone can make the folder in /tmp first
    if not stat.S_ISDIR(details.st_mode) or details.st_uid != os.getuid():
        raise PermissionError
    return folder / f"{session}.json"


def with_state(session, check, *, create):
    """Runs a check on the session's state and saves what it changed; parallel calls wait for each other."""
    path = state_path(session)
    if not create and not path.exists():
        return None
    with os.fdopen(os.open(path, os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600), "r+", encoding="utf-8") as file:
        fcntl.flock(file, fcntl.LOCK_EX)
        state = {"source": 0, "test": 0, "files": [], "repositories": [], "edited_since_stop": False, "warned": {}, "fired": {}, "calls": 0, "scope_warned": [], "nix_dry_run": False}
        try:
            state.update(json.load(file))
        except ValueError:
            pass  # A new file, or one cut short by a killed run
        answer = check(state)
        file.seek(0)
        file.truncate()
        json.dump(state, file)
    return answer


# Files ##############################################################################################################################################


def git(folder, *arguments):
    """Runs git in a folder and returns its output, or None when it fails."""
    try:
        result = subprocess.run(
            # A hook that took git's locks could fail a commit that is running
            ["git", "--no-optional-locks", "-C", str(folder), *arguments],
            capture_output=True,
            timeout=GIT_TIMEOUT_IN_SECONDS,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return None
    return result.stdout.decode("utf-8", "replace") if result.returncode == 0 else None


def git_folders(folder):
    """The git folder of a checkout and the one its repository shares, which differ in a linked worktree; None outside a repository."""
    output = git(folder, "rev-parse", "--path-format=absolute", "--git-dir", "--git-common-dir")
    return [os.path.realpath(line) for line in output.splitlines()] if output else None


def edited_path(call):
    """The real path of the file that an editing tool is called on."""
    given = call["tool_input"]
    return Path(os.path.realpath(given.get("file_path") or given["notebook_path"]))


def counted(path):
    """The repository of a file and its path in it, or None when the file does not count."""
    top = git(path.parent, "rev-parse", "--show-toplevel")
    if not top:
        return None
    top = Path(top.rstrip("\n"))
    relative = PurePosixPath(path.relative_to(top))
    generated = GENERATED_FOLDERS.intersection(relative.parts[:-1]) or any(fnmatch(relative.name, name) for name in GENERATED_NAMES)
    if generated or git(top, "check-ignore", "-q", "--", str(relative)) is not None:
        return None
    return top, relative


def is_test(relative):
    return bool(TEST_FOLDERS.intersection(relative.parts[:-1])) or any(fnmatch(relative.name, name) for name in TEST_NAMES)


def line_count(text):
    return len(text.splitlines())


def difference(old, new):
    """The number of lines added and removed between two texts."""
    before, after = old.splitlines(), new.splitlines()
    return sum(
        (old_end - old_start) + (new_end - new_start)
        for kind, old_start, old_end, new_start, new_end in difflib.SequenceMatcher(None, before, after).get_opcodes()
        if kind != "equal"
    )


def changed_lines(call):
    """The number of lines one call of an editing tool changed."""
    tool, given, response = call["tool_name"], call["tool_input"], call.get("tool_response")
    if tool == "Write":
        # The patch is not in the hook documentation; without it, all of the content counts
        patch = response.get("structuredPatch") if isinstance(response, dict) else None
        if patch:
            return sum(line[:1] in ("+", "-") for hunk in patch for line in hunk["lines"])
        return line_count(given["content"])
    if tool == "NotebookEdit":
        return line_count(given.get("new_source", ""))
    edits = given["edits"] if tool == "MultiEdit" else [given]
    return sum(difference(edit["old_string"], edit["new_string"]) for edit in edits)


# After an edit ######################################################################################################################################


def file_too_big(state, path, top, relative):
    """Warns of a file over the limit, once until it has grown by a step."""
    lines = line_count(path.read_text(encoding="utf-8", errors="replace"))
    warned = state["warned"].get(str(path))
    if lines <= FILE_LINES or (warned is not None and lines < warned + FILE_WARNING_STEP):
        return None
    if lines <= line_count(git(top, "show", f"HEAD:{relative}") or ""):
        return None
    state["warned"][str(path)] = lines
    return (
        f"`{path}` is now {lines} lines, over the {FILE_LINES}-line limit, and longer than at its last commit. "
        "Split it or trim it; if it must stay this size, say why in one line in your reply."
    )


def out_of_scope(state, top):
    """Warns once of each repository other than the one the session started in; a worktree of that one is no other."""
    started = os.environ.get("CLAUDE_PROJECT_DIR")
    home, here = git_folders(started) if started else None, git_folders(top)
    if not home or not here or here[1] == home[1] or here[1] in state["scope_warned"]:
        return None
    state["scope_warned"].append(here[1])
    return (
        f"Rule 4 (scope): first edit in `{top}`, which is not the repository this session started in. "
        "Is it in the task? If not, undo it and note the idea in one line."
    )


def after_edit(call):
    """Counts the edit, and returns the warnings it brings."""
    # Managed hooks also run after some failed calls, whose response is the error as text
    if isinstance(call.get("tool_response"), str):
        return None
    path = edited_path(call)
    found = counted(path)
    if not found:
        return None
    top, relative = found

    def check(state):
        state["test" if is_test(relative) else "source"] += changed_lines(call)
        state["files"] = sorted({*state["files"], str(path)})
        state["repositories"] = sorted({*state["repositories"], str(top)})
        state["edited_since_stop"] = True
        return "\n".join(filter(None, [out_of_scope(state, top), file_too_big(state, path, top, relative)]))

    return with_state(call["session_id"], check, create=True)


# After any tool ####################################################################################################################################


def stop_and_think(call):
    """Counts the tool calls since the owner's last message, and says so at every full count."""

    def check(state):
        state["calls"] += 1
        if state["calls"] % THINK_EVERY:
            return None
        return (
            f"Stop and think: {state['calls']} tool calls since the owner's last message. State the task in one line, and the check "
            "that shows it is done. Are you looping, digressing, or doing work the task does not need? If so, drop it and take the "
            "shortest path to that check. If you are stuck, stop and say what blocks you."
        )

    return with_state(call["session_id"], check, create=True)


def after_tool(call):
    """Gives the session every warning that this tool call brings."""
    warnings = [after_edit(call) if call["tool_name"] in EDIT_TOOLS else None, stop_and_think(call)]
    text = "\n".join(filter(None, warnings))
    return {"hookSpecificOutput": {"hookEventName": "PostToolUse", "additionalContext": text}} if text else None


def at_prompt(call):
    """Starts the count of tool calls again, since the owner has spoken."""
    with_state(call["session_id"], lambda state: state.update(calls=0), create=False)


# Before an edit #####################################################################################################################################


def refusal(reason):
    return "deny", f"{reason} {NO_WAY_AROUND}"


def private_word(text, place):
    """Refuses text with a word of the private list, naming only the line it is on, unless the place is in a folder that the list allows."""
    path = Path(WORD_LIST).expanduser()
    if not path.exists():
        return None
    lines = [line.strip() for line in path.read_text(encoding="utf-8", errors="replace").splitlines()]
    allowed = ["~/.claude", *(line[6:].strip() for line in lines if line.startswith("allow "))]
    if any(Path(os.path.realpath(place)).is_relative_to(os.path.realpath(os.path.expanduser(folder))) for folder in allowed):
        return None
    text = text.casefold()
    for number, line in enumerate(lines, 1):
        if len(line) >= WORD_LENGTH and not line.startswith(("#", "allow ")) and line.casefold() in text:
            return refusal(f"Rule 1 (identity): this contains line {number} of the word list, which must not be written here.")
    return None


def new_workflow(path):
    """Has Claude Code ask the user about a workflow file that does not exist yet."""
    if not WORKFLOW_PATH.search(str(path)) or path.exists():
        return None
    return "ask", "This would add a new CI workflow file. The owner's rule: add no infrastructure the task does not need."


def shared_checkout(path):
    """Refuses an edit to a tracked file in a main checkout whose repository has other worktrees."""
    folders = git_folders(path.parent)
    if not folders or folders[0] != folders[1] or git(path.parent, "ls-files", "--error-unmatch", "--", str(path)) is None:
        return None
    # A worktree whose folder is gone stays listed as prunable
    listed = (git(path.parent, "worktree", "list", "--porcelain") or "").split("\n\n")
    worktrees = [entry for entry in listed if entry.startswith("worktree ") and "\nprunable" not in entry]
    if len(worktrees) < 2:
        return None
    return refusal("Rule 5 (nothing is destroyed): this file is tracked in a main checkout that has other worktrees. Work in a worktree of your own.")


def before_edit(call):
    given, path = call["tool_input"], edited_path(call)
    texts = [given.get("content"), given.get("new_string"), given.get("new_source"), *(edit.get("new_string") for edit in given.get("edits", []))]
    return [private_word("\n".join(filter(None, texts)), path), shared_checkout(path), new_workflow(path)]


# Before a shell command #############################################################################################################################


class Segment(NamedTuple):
    """One simple command of a command line."""

    words: list  # Without quotes, and without the assignments and wrappers such as sudo before the program
    inputs: list  # The files read with "<"
    piped: bool  # Whether its output goes into the next command

    @property
    def text(self):
        return " ".join(self.words)


def bare_command(words):
    """The words of a command from its program on, by the program's name alone."""
    while words and (words[0] in WRAPPERS or ASSIGNMENT.match(words[0])):
        wrapper, *words = words
        while wrapper in WRAPPERS and words and words[0].startswith("-"):
            words = words[1:]
        if wrapper == "timeout":
            words = words[1:]
    return [os.path.basename(words[0]), *words[1:]] if words else []


def segments(command):
    """The simple commands of a command line, then those in the $(...) of its words; the text of a here-document is left out."""
    found, nested, words, inputs = [], [], [], []
    for token in TOKEN.finditer(HEREDOC.sub(r"\3", command).replace("\\\n", " ") + "\n"):
        kind, text = token.lastgroup, token[0]
        if kind == "operator":
            if words or inputs:
                found.append(Segment(bare_command(words), inputs, text in ("|", "|&")))
            words, inputs = [], []
            continue
        if kind != "comment" and not text.startswith("'"):
            nested += [segment for inner in re.findall(r"\$\((.*)\)", text, re.DOTALL) for segment in segments(inner)]
        plain = re.sub(r"\\(.)|['\"]", r"\1", text, flags=re.DOTALL)
        if kind == "word":
            words.append(plain)
        elif kind == "redirect" and re.match(r"<[^<&]", plain):
            inputs.append(plain[1:].strip())
    return found + nested


def secret_shown(segment):
    """Refuses a command that shows or copies a secret, or decrypts one, without handing it straight to another command."""
    program, *paths = segment.words or [""]
    if program == "cp":
        paths = paths[:-1]  # A copy may write to such a path
    reads = program in READERS and any(SECRET_PATH.search(path) for path in paths + segment.inputs)
    if segment.piped or not (reads or DECRYPT.match(segment.text)):
        return None
    return refusal(
        "Rule 2 (secrets): this would show, copy or load a secret. A secret that has to move is piped straight from its source to its consumer."
    )


def git_arguments(words):
    """A git command from its subcommand on, without the options before it."""
    words = words[1:]
    while words and words[0].startswith("-"):
        words = words[2 if words[0] in ("-C", "-c", "--git-dir", "--work-tree") else 1 :]
    return words or [""]


def has_flag(words, letter, name):
    """Whether an option is among the words, by its letter, alone or with others, or by its name."""
    return any(word == name or re.match(rf"-[a-zA-Z]*{letter}", word) for word in words)


def throws_away(words):
    """Whether a command can destroy work or files outside /tmp."""
    if words[:1] == ["rm"]:
        targets = [os.path.normpath(word) for word in words[1:] if not word.startswith("-")]
        forced = has_flag(words, "[rR]", "--recursive") and has_flag(words, "f", "--force")
        return forced and not (targets and all(target.startswith("/tmp/") for target in targets))
    if words[:1] != ["git"]:
        return False
    subcommand, *rest = git_arguments(words)
    return {
        "reset": "--hard" in rest,
        "clean": not has_flag(rest, "n", "--dry-run"),
        "checkout": "--" in rest[:-1] or "." in rest,
        "restore": not has_flag(rest, "S", "--staged") or has_flag(rest, "W", "--worktree"),
        "branch": has_flag(rest, "D", "-D"),
    }.get(subcommand, False)


def destructive(segment):
    if not throws_away(segment.words):
        return None
    return "ask", f"Rule 5 (nothing is destroyed): `{segment.text[:200]}` can throw away work or files for good."


def nix_without_dry_run(call, parts):
    """Refuses a Nix build until the session has made a dry run, and remembers the dry run."""
    dry = any(NIX_DRY_RUN.match(part.text) for part in parts)
    if any(NIX_BUILD.match(part.text) and not NIX_DRY_RUN.match(part.text) for part in parts):
        if with_state(call["session_id"], lambda state: state["nix_dry_run"], create=False):
            return None
        return "deny", (
            "Rule 8: dry-run the Nix build first (`--dry-run`), and stop if it would compile more than a few small things. "
            "After a dry run in this session this command is allowed."
        )
    if dry:
        with_state(call["session_id"], lambda state: state.update(nix_dry_run=True), create=True)
    return None


def heavy_in_background(call, parts):
    if not call["tool_input"].get("run_in_background") or not any(HEAVY.match(part.text) and not NIX_DRY_RUN.match(part.text) for part in parts):
        return None
    return "warn", (
        "Rule 8 (one heavy job at a time): start no other build, test run, emulator or model until this one has finished, "
        "and stop it by its process id when the task ends."
    )


def waits_badly(parts):
    """Refuses a long sleep, and a process looked up by its name."""
    sleeps = [
        sum(float(time[1]) * SECONDS[time[2]] for time in map(SLEEP_TIME.fullmatch, part.words[1:]) if time)
        for part in parts
        if part.words[:1] == ["sleep"]
    ]
    looks_up = any(part.piped and part.words[:1] == ["ps"] and after.words[:1] == ["grep"] for part, after in zip(parts, parts[1:]))
    if not looks_up and max(sleeps, default=0) < SLEEP_SECONDS:
        return None
    return refusal("Rule 10 (waiting for a job): wait on the shell tool's own background notice, or on a process id with a time limit.")


def full_suite(segment):
    """Warns of a test command that names no file and no filter."""
    suite = FULL_SUITE.match(segment.text)
    rest = segment.text[suite.end() :].split() if suite else []
    if not suite or "--" in rest[:-1] or any(not word.startswith("-") or re.match("-[kt]", word) for word in rest):
        return None
    return "warn", "Rule 14 (test only what could break): this runs the whole suite. Run only the tests that cover the change; CI runs the rest."


def before_command(call):
    command = call["tool_input"]["command"]
    parts = segments(command)
    return [
        private_word(command, call["cwd"]),
        *map(secret_shown, parts),
        *map(destructive, parts),
        nix_without_dry_run(call, parts),
        waits_badly(parts),
        heavy_in_background(call, parts),
        *map(full_suite, parts),
    ]


def before_tool(call):
    """Gives the strongest answer of the checks on a tool call: a refusal, else a question to the user, else the warnings."""
    checks = before_command if call["tool_name"] == "Bash" else before_edit
    answers = list(filter(None, checks(call)))
    for kind in ("deny", "ask", "warn"):
        text = "\n".join(dict.fromkeys(reason for given, reason in answers if given == kind))
        if text:
            decision = {"additionalContext": text} if kind == "warn" else {"permissionDecision": kind, "permissionDecisionReason": text}
            return {"hookSpecificOutput": {"hookEventName": "PreToolUse", **decision}}
    return None


# At a stop ##########################################################################################################################################


def crossed(state, name, value, limit):
    """Whether a count is over its limit for the first time, or has doubled since it last was reported."""
    if value <= limit or value < 2 * state["fired"].get(name, 0):
        return False
    state["fired"][name] = value
    return True


def change_too_big(state):
    lines, files = state["source"] + state["test"], len(state["files"])
    # Both are always looked at, so that one report covers both
    if not any([crossed(state, "lines", lines, CHANGE_LINES), crossed(state, "files", files, CHANGE_FILES)]):
        return None
    return (
        f"This session has changed {lines} lines in {files} files; the limits are {CHANGE_LINES} lines and {CHANGE_FILES} files. "
        f"Cut what the task does not need, or state in one line why the size is needed. {LAST_BLOCK}"
    )


def tests_outweigh_code(state):
    source, test = state["source"], state["test"]
    if test <= source or not crossed(state, "test", test, TEST_FLOOR):
        return None
    return (
        f"This session has changed {test} lines of tests and {source} lines of source. "
        f"Keep only the tests for behaviour that changed. {LAST_BLOCK}"
    )


def not_landed(state, reply):
    if not state["edited_since_stop"] or NOT_DONE.search(reply):
        return None
    unlanded = []
    for top in state["repositories"]:
        problems = []
        if git(top, "status", "--porcelain"):
            problems.append("uncommitted changes")
        # A repository without a remote has nowhere to push to
        if git(top, "remote") and int(git(top, "rev-list", "--count", "HEAD", "--not", "--remotes") or 0) > 0:
            problems.append("unpushed commits")
        if problems:
            unlanded.append(f"{top} ({' and '.join(problems)})")
    if not unlanded:
        return None
    return (
        f"Not landed: {', '.join(unlanded)}. Land it, or give the one thing needed in a reply that starts with `NOT DONE:` "
        f"or has the Status PARTIAL or BLOCKED. {LAST_BLOCK}"
    )


def reply_format(state, reply):
    if not state["edited_since_stop"] or FORMATTED.search(reply):
        return None
    return (
        "Rule 16 (the reply format): files were edited, and the reply has no `## Status`. Use these headings: `## Status` (DONE | PARTIAL | BLOCKED, "
        f"then a `Landed:` line), `## Changes`, `## Verification`, `## Scope Check`, `## Next Action`. {LAST_BLOCK}"
    )


def evidence(reply):
    if not DONE.search(reply) or EVIDENCE.search(reply):
        return None
    return (
        "Rules 3 and 12 (evidence; done is a check): the Status is DONE, but `## Verification` has no `Command:` line. "
        f"Say which check was run and its result, or change the Status. {LAST_BLOCK}"
    )


def left_behind(state, reply):
    """Reports the worktrees and branches that a finished session leaves."""
    if not state["edited_since_stop"] or not DONE.search(reply):
        return None
    left = []
    for top in state["repositories"]:
        folders, branch = git_folders(top), (git(top, "branch", "--show-current") or "").strip()
        if folders and (folders[0] != folders[1] or branch not in ("", "main", "master")):
            left.append(f"{top} (branch {branch or 'detached'})")
    if not left:
        return None
    return f"Rule 15 (land it and finish): still there: {', '.join(left)}. Remove your worktree and branch, or say in one line why it stays. {LAST_BLOCK}"


def at_stop(call):
    """Blocks the stop with every message there is, unless this stop follows a blocked one or the session only waits."""
    if call.get("stop_hook_active") or call.get("background_tasks") or call.get("session_crons"):
        return None

    def check(state):
        reply = call.get("last_assistant_message") or ""
        messages = [
            change_too_big(state),
            tests_outweigh_code(state),
            not_landed(state, reply),
            reply_format(state, reply),
            evidence(reply),
            left_behind(state, reply),
        ]
        state["edited_since_stop"] = False
        reason = "\n".join(filter(None, messages))
        return {"decision": "block", "reason": reason} if reason else None

    return with_state(call["session_id"], check, create=False)


def main():
    try:
        call = json.load(sys.stdin)
        answer = {"PostToolUse": after_tool, "UserPromptSubmit": at_prompt, "PreToolUse": before_tool, "Stop": at_stop}[call["hook_event_name"]](call)
        if answer:
            print(json.dumps(answer))
    except Exception:  # pylint: disable=broad-exception-caught
        pass


if __name__ == "__main__":
    main()
