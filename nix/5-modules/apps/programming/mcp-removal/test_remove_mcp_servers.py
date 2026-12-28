"""Tests the removal on files made for the run, with made-up tokens: python3 test_remove_mcp_servers.py"""

import contextlib
import copy
import io
import json
import os
import signal
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from pathlib import Path
from unittest import mock

import remove_mcp_servers as removal

SCRIPT = Path(removal.__file__)
TOKEN = "made-up-token"
SERVER = {"type": "http", "url": "https://example.com/mcp", "headers": {"Authorization": f"Bearer {TOKEN}"}}

STATE = {
    "oauthAccount": {"emailAddress": "user@example.com"},
    "numStartups": 12345678901234567890,
    "cost": 0.1234567890123456,
    "note": "é \U0001f600 \u2028 \ud800",
    "nothing": None,
    "empty": {},
    "claudeAiMcpEverConnected": ["claude.ai Example"],
    "mcpServers": {"first": SERVER, "second": {"command": "npx", "env": {"KEY": TOKEN}}},
    "projects": {
        "/one": {"mcpServers": {"third": SERVER}, "history": [{"display": "mcpServers"}], "disabledMcpServers": ["first"]},
        "/two": {"mcpServers": {}, "allowedTools": []},
        "/three": {"hasTrustDialogAccepted": True},
        "/four": None,
    },
}


def expected():
    state = copy.deepcopy(STATE)
    state["mcpServers"] = state["projects"]["/one"]["mcpServers"] = {}
    return state


class RemovalTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(prefix="mcp-removal-")
        self.addCleanup(folder.cleanup)
        self.file = Path(folder.name).resolve() / ".claude.json"
        self.lock = Path(f"{self.file}.lock")
        self.copy = Path(f"{self.file}.mcp-removal")
        self.write(STATE)
        self.file.chmod(0o600)

    # Helpers ----------------------------------------------------------------------------------------------------------------------------------------

    def write(self, state):
        self.file.write_text(json.dumps(state))

    def read(self):
        return json.loads(self.file.read_text())

    def remove(self, *files):
        return subprocess.run([sys.executable, "-I", SCRIPT, *(files or [self.file])], capture_output=True, text=True, timeout=60)

    def assert_nothing_left_behind(self):
        self.assertEqual(os.listdir(self.file.parent), [".claude.json"])

    # Lists ------------------------------------------------------------------------------------------------------------------------------------------

    def test_only_the_servers_go(self):
        result = self.remove()
        self.assertEqual((result.returncode, result.stdout, result.stderr), (0, f"{self.file}: servers removed\n", ""))
        self.assertEqual(self.read(), expected())
        self.assertEqual(list(self.read()), list(expected()))
        self.assertNotIn(TOKEN, self.file.read_text())
        self.assertEqual(self.file.stat().st_mode & 0o777, 0o600)
        self.assert_nothing_left_behind()

    def test_wrongly_typed_values(self):
        lists = [None, [SERVER], TOKEN, 7, {"first": SERVER}]
        projects = [None, TOKEN, 7, [], [{"mcpServers": {"first": SERVER}, "kept": 1}, None], {"/one": [], "/two": TOKEN}]
        for servers in lists:
            for project in projects:
                with self.subTest(servers=servers, projects=project):
                    self.write({"mcpServers": servers, "projects": copy.deepcopy(project), "kept": True})
                    result = self.remove()
                    self.assertEqual((result.returncode, result.stderr), (0, ""))
                    left = self.read()
                    self.assertEqual((left["mcpServers"], left["kept"]), ({}, True))
                    self.assertNotIn("Bearer", self.file.read_text())
                    if isinstance(project, list) and project:
                        self.assertEqual(left["projects"], [{"mcpServers": {}, "kept": 1}, None])
                    else:
                        self.assertEqual(left["projects"], project)

    def test_second_run_does_not_touch_the_file(self):
        self.remove()
        before = removal.identity(self.file)
        self.assertEqual(self.remove().stdout, f"{self.file}: no servers\n")
        self.assertEqual(removal.identity(self.file), before)

    # Files ------------------------------------------------------------------------------------------------------------------------------------------

    def test_missing_or_empty_file(self):
        self.file.write_text("")
        self.assertEqual(self.remove().returncode, 0)
        self.assertEqual(self.file.read_text(), "")
        self.file.unlink()
        self.assertEqual(self.remove().returncode, 0)
        self.assertEqual(self.remove(self.file.parent / "missing/file.json").returncode, 0)
        self.assertEqual(os.listdir(self.file.parent), [])

    def test_broken_file_is_left_and_the_next_one_is_still_cleaned(self):
        for broken in [f'{{"mcpServers": "{TOKEN}"', f'["{TOKEN}"]', "null"]:
            with self.subTest(broken):
                other = self.file.with_name("broken.json")
                other.write_text(broken)
                self.write(STATE)
                result = self.remove(other, self.file)
                self.assertEqual(result.returncode, 1)
                self.assertIn("not a JSON object", result.stderr)
                self.assertNotIn(TOKEN, result.stdout + result.stderr)
                self.assertEqual(other.read_text(), broken)
                self.assertEqual(self.read(), expected())

    def test_copy_left_by_a_killed_run_is_removed(self):
        for state in [STATE, expected()]:
            self.write(state)
            self.copy.write_text("left behind")
            self.assertEqual(self.remove().returncode, 0)
            self.assert_nothing_left_behind()

    def test_stopped_run_leaves_nothing(self):
        script = (
            "import sys, time; sys.path.insert(0, sys.argv.pop(1)); import remove_mcp_servers as removal\n"
            "removal.os.replace = lambda *_: (print('ready', flush=True), time.sleep(30)); removal.main()"
        )
        process = subprocess.Popen([sys.executable, "-c", script, SCRIPT.parent, self.file], stdout=subprocess.PIPE, text=True)
        self.assertEqual(process.stdout.readline(), "ready\n")
        self.assertTrue(self.copy.exists())
        process.send_signal(signal.SIGTERM)
        process.communicate(timeout=20)
        self.assertEqual(process.returncode, 1)
        self.assertEqual(self.read(), STATE)
        self.assert_nothing_left_behind()

    # Other writers ----------------------------------------------------------------------------------------------------------------------------------

    def test_waits_for_a_writer(self):
        self.lock.mkdir()

        def finish_writing():
            time.sleep(1)
            self.write({**STATE, "written": "meanwhile"})
            self.lock.rmdir()

        writer = threading.Thread(target=finish_writing)
        writer.start()
        self.assertEqual(self.remove().returncode, 0)
        writer.join()
        self.assertEqual(self.read(), {**expected(), "written": "meanwhile"})
        self.assert_nothing_left_behind()

    def test_abandoned_lock_is_taken_over(self):
        self.lock.mkdir()
        os.utime(self.lock, (1, 1))
        self.assertEqual(self.remove().stdout, f"{self.file}: servers removed\n")
        self.assert_nothing_left_behind()

    def interrupt_first_write(self, interruption):
        """Cleans the file while another program steps in just before the first replacement."""
        write_copy = removal.write_copy
        calls = []

        def interrupted(*arguments):
            write_copy(*arguments)
            if not calls:
                interruption()
            calls.append(1)

        with mock.patch.object(removal, "write_copy", interrupted):
            outcome = removal.clean(self.file)
        self.assertEqual((outcome, len(calls)), (("servers removed", True), 2))

    def test_file_changed_meanwhile_is_read_again(self):
        self.interrupt_first_write(lambda: self.write({**STATE, "written": "meanwhile"}))
        self.assertEqual(self.read(), {**expected(), "written": "meanwhile"})
        self.assert_nothing_left_behind()

    def test_lost_lock_starts_again_and_is_not_released(self):
        taken = []

        def take_over():
            self.lock.rmdir()
            self.lock.mkdir()
            os.utime(self.lock, (time.time() - 9, time.time() - 9))
            taken.append(removal.identity(self.lock))

        real_sleep = time.sleep

        def note_lock(seconds):
            if len(taken) == 1:
                taken.append(removal.identity(self.lock))
            real_sleep(seconds)

        with mock.patch.object(removal.time, "sleep", note_lock):
            self.interrupt_first_write(take_over)
        self.assertEqual(taken[0], taken[1])
        self.assertEqual(self.read(), expected())
        self.assert_nothing_left_behind()

    def test_time_limit(self):
        def always_changed(*_arguments):
            self.write(STATE)

        with mock.patch.object(removal, "TIME_LIMIT_IN_SECONDS", 0.5):
            self.lock.mkdir()
            self.assertEqual(removal.clean(self.file), ("left as it is: another program holds its lock", False))
            self.assertTrue(self.lock.exists())
            self.lock.rmdir()

            with mock.patch.object(removal, "write_copy", always_changed):
                self.assertEqual(removal.clean(self.file), ("left as it is: other programs keep changing it", False))
        self.assertEqual(self.read(), STATE)
        self.assert_nothing_left_behind()

    def test_exit_code_when_the_lock_stays_held(self):
        self.lock.mkdir()
        output = io.StringIO()
        arguments = mock.patch.object(sys, "argv", ["script", str(self.file)])
        limit = mock.patch.object(removal, "TIME_LIMIT_IN_SECONDS", 0.2)
        with arguments, limit, contextlib.redirect_stderr(output), self.assertRaises(SystemExit) as ended:
            removal.main()
        signal.signal(signal.SIGTERM, signal.SIG_DFL)
        self.assertEqual(ended.exception.code, 1)
        self.assertIn("holds its lock", output.getvalue())


if __name__ == "__main__":
    unittest.main(verbosity=2)
