"""Empties the MCP server lists, with the tokens they carry, in coding agents' JSON files: remove_mcp_servers.py <file>...

Covers the user's list and each project's own, and leaves every other value as it is. Prints paths and outcomes, never a name or a value.
"""

import contextlib
import json
import os
import signal
import sys
import time
from pathlib import Path

TIME_LIMIT_IN_SECONDS = 30
PAUSE_IN_SECONDS = 0.05
# Claude Code takes over a lock this old, so this script does the same.
ABANDONED_LOCK_IN_SECONDS = 10


class Interrupted(Exception):
    """The lock was taken over or the file was changed by another program, so the work starts again."""


# Lock ###############################################################################################################################################


def identity(path):
    """What tells a file or folder from a later one at the same path, or None when it is gone."""
    try:
        details = os.stat(path)
    except FileNotFoundError:
        return None
    return details.st_ino, details.st_mtime_ns, details.st_size


def take_lock(folder, deadline):
    """Makes the folder that Claude Code uses as its lock on the file, and returns its identity."""
    while True:
        try:
            folder.mkdir()
            return identity(folder)
        except FileExistsError:
            with contextlib.suppress(OSError):
                if time.time() - folder.stat().st_mtime > ABANDONED_LOCK_IN_SECONDS:
                    folder.rmdir()
                    continue
        if time.monotonic() > deadline:
            raise TimeoutError
        time.sleep(PAUSE_IN_SECONDS)


@contextlib.contextmanager
def lock(folder, deadline):
    """Holds the lock, and lets go of it only while it is still this script's own."""
    own = take_lock(folder, deadline)
    try:
        yield own
    finally:
        if identity(folder) == own:
            with contextlib.suppress(OSError):
                folder.rmdir()


# Lists ##############################################################################################################################################


def empty_lists(state):
    """Empties every server list in the state, whatever its type, and returns whether any held something."""
    projects = state.get("projects")
    if isinstance(projects, dict):
        projects = list(projects.values())
    holders = [state, *(projects if isinstance(projects, list) else [])]
    changed = False
    for holder in holders:
        if isinstance(holder, dict) and holder.get("mcpServers", {}) != {}:
            holder["mcpServers"] = {}
            changed = True
    return changed


# File ###############################################################################################################################################


def write_copy(copy, state, mode):
    """Writes the state to a new file beside the original."""
    descriptor = os.open(copy, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    with os.fdopen(descriptor, "w", encoding="utf-8") as file:
        json.dump(state, file, indent=2)
        file.flush()
        os.fsync(file.fileno())
        os.fchmod(file.fileno(), mode)


def clean_once(path, deadline):
    """Empties the lists in one file and returns the outcome; raises Interrupted when another program got in between."""
    folder = Path(f"{path}.lock")
    # The name is always the same, so a copy left by a killed run is removed by the next one.
    copy = Path(f"{path}.mcp-removal")
    with lock(folder, deadline) as own:
        copy.unlink(missing_ok=True)
        found = identity(path)
        if found is None:
            return "no file"
        content = path.read_bytes()
        if not content.strip():
            return "empty file"
        state = json.loads(content)
        if not isinstance(state, dict):
            raise ValueError
        if not empty_lists(state):
            return "no servers"
        try:
            write_copy(copy, state, path.stat().st_mode & 0o777)
            if identity(folder) != own or identity(path) != found:
                raise Interrupted
            os.replace(copy, path)
        finally:
            copy.unlink(missing_ok=True)
        return "servers removed"


def clean(path):
    """Cleans one file, starting again while other programs interrupt; returns the outcome and whether it is a good one."""
    deadline = time.monotonic() + TIME_LIMIT_IN_SECONDS
    while True:
        try:
            return clean_once(path, deadline), True
        except Interrupted:
            if time.monotonic() > deadline:
                return "left as it is: other programs keep changing it", False
            time.sleep(PAUSE_IN_SECONDS)
        except TimeoutError:
            return "left as it is: another program holds its lock", False
        except ValueError:
            return "left as it is: not a JSON object", False
        except OSError as error:
            return f"left as it is: {error.strerror}", False


def main():
    # A stop request ends the script through its clean-up steps.
    signal.signal(signal.SIGTERM, lambda _number, _frame: sys.exit(1))
    all_good = True
    for argument in sys.argv[1:]:
        path = Path(argument).resolve()
        outcome, good = clean(path) if path.parent.is_dir() else ("no file", True)
        print(f"{path}: {outcome}", file=sys.stdout if good else sys.stderr, flush=True)
        all_good = all_good and good
    sys.exit(0 if all_good else 1)


if __name__ == "__main__":
    main()
