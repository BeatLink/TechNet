"""Claude Code hooks against bloat and unlanded work: reads one hook call as JSON on stdin and prints Claude Code's JSON answer, or nothing.

After an edit it warns of a file too big; after many tool calls on one message it tells the session to stop and think; before a write it asks about a new workflow file; at a stop it blocks once for a change too big, for
tests that outweigh the code, and for work not landed. An error is always silent, so that a broken check never holds up a session.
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

FILE_LINES = 500  # Lines in one file
CHANGE_LINES = 400  # Lines a session changes, source and tests together
CHANGE_FILES = 15  # Files a session changes
TEST_FLOOR = 50  # Changed test lines below which the tests are not weighed against the code
FILE_WARNING_STEP = 100  # Lines a file grows by before it is warned of again
THINK_EVERY = 40  # Tool calls since the owner's last message before the session is told to stop and think
GIT_TIMEOUT_IN_SECONDS = 5

GENERATED_NAMES = ("package-lock.json", "*.lock", "*.min.js", "*.svg", "*.snap")
GENERATED_FOLDERS = {"node_modules", "dist"}
TEST_FOLDERS = {"test", "tests", "__tests__"}
TEST_NAMES = ("*.test.*", "*.spec.*", "*_test.*", "test_*")
EDIT_TOOLS = {"Edit", "Write", "MultiEdit", "NotebookEdit"}
WORKFLOW_PATH = re.compile(r"(^|/)\.github/workflows/")

# The owner's reply format has a "## Status" section of DONE, PARTIAL or BLOCKED
NOT_DONE = re.compile(r"\A\s*NOT DONE:|^#+ *Status\s+\W*(PARTIAL|BLOCKED)\b", re.MULTILINE)
LAST_BLOCK = "A stop after this one will not be blocked."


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
        state = {"source": 0, "test": 0, "files": [], "repositories": [], "edited_since_stop": False, "warned": {}, "fired": {}, "calls": 0}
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


def after_edit(call):
    """Counts the edit, and returns a warning when it leaves a file too big."""
    # Managed hooks also run after some failed calls, whose response is the error as text
    if isinstance(call.get("tool_response"), str):
        return None
    given = call["tool_input"]
    path = Path(os.path.realpath(given.get("file_path") or given["notebook_path"]))
    found = counted(path)
    if not found:
        return None
    top, relative = found

    def check(state):
        state["test" if is_test(relative) else "source"] += changed_lines(call)
        state["files"] = sorted({*state["files"], str(path)})
        state["repositories"] = sorted({*state["repositories"], str(top)})
        state["edited_since_stop"] = True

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


# Before a write #####################################################################################################################################


def before_write(call):
    """Has Claude Code ask the user about a workflow file that does not exist yet."""
    path = call["tool_input"]["file_path"]
    if not WORKFLOW_PATH.search(path) or os.path.exists(path):
        return None
    return {
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "ask",
            "permissionDecisionReason": "This would add a new CI workflow file. The owner's rule: add no infrastructure the task does not need.",
        }
    }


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


def at_stop(call):
    """Blocks the stop with every message there is, unless this stop follows a blocked one or the session only waits."""
    if call.get("stop_hook_active") or call.get("background_tasks") or call.get("session_crons"):
        return None

    def check(state):
        messages = [change_too_big(state), tests_outweigh_code(state), not_landed(state, call.get("last_assistant_message") or "")]
        state["edited_since_stop"] = False
        reason = "\n".join(filter(None, messages))
        return {"decision": "block", "reason": reason} if reason else None

    return with_state(call["session_id"], check, create=False)


def main():
    try:
        call = json.load(sys.stdin)
        answer = {"PostToolUse": after_tool, "UserPromptSubmit": at_prompt, "PreToolUse": before_write, "Stop": at_stop}[call["hook_event_name"]](call)
        if answer:
            print(json.dumps(answer))
    except Exception:  # pylint: disable=broad-exception-caught
        pass


if __name__ == "__main__":
    main()
