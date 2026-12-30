"""Tests the settings script on files made for the run: python3 -B test_enable_secret_service.py"""

import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import enable_secret_service

SCRIPT = Path(enable_secret_service.__file__)
SECRET = b"made-up-key"
BEFORE = b"[General]\nConfigVersion=2\n\n[Browser]\nEnabled=false\nKey=" + SECRET + b"\n\n"
AFTER = b"\n[SSHAgent]\nEnabled=false\nOdd line \xff\\x1\n"


class EnableSecretServiceTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(prefix="keepassxc-settings-")
        self.addCleanup(folder.cleanup)
        self.file = Path(folder.name).resolve() / "keepassxc.ini"

    def run_script(self):
        return subprocess.run([sys.executable, "-I", SCRIPT, self.file], capture_output=True, timeout=20)

    def assert_change(self, before, after):
        self.file.write_bytes(before)
        self.file.chmod(0o640)
        result = self.run_script()
        self.assertEqual((result.returncode, result.stderr), (0, b""))
        self.assertNotIn(SECRET, result.stdout)
        self.assertEqual(self.file.read_bytes(), after)
        self.assertEqual(self.file.stat().st_mode & 0o777, 0o640)
        self.assertEqual(os.listdir(self.file.parent), ["keepassxc.ini"])

    # Settings ---------------------------------------------------------------------------------------------------------------------------------------

    def test_only_the_one_key_changes(self):
        for value in [b"false", b"", b" false ", b"0"]:
            with self.subTest(value):
                section = b"[FdoSecrets]\nConfirmAccessItem=true\nEnabled=%s\nOther=1\n"
                self.assert_change(BEFORE + section % value + AFTER, BEFORE + section % b"true" + AFTER)

    def test_missing_key(self):
        self.assert_change(BEFORE + b"[FdoSecrets]\nOther=1\n" + AFTER, BEFORE + b"[FdoSecrets]\nEnabled=true\nOther=1\n" + AFTER)

    def test_missing_section(self):
        self.assert_change(BEFORE + AFTER, BEFORE + AFTER + b"[FdoSecrets]\nEnabled=true\n")

    def test_last_line_without_an_ending(self):
        self.assert_change(b"[FdoSecrets]\nEnabled=false", b"[FdoSecrets]\nEnabled=true")
        self.assert_change(b"[FdoSecrets]", b"[FdoSecrets]\nEnabled=true\n")
        self.assert_change(b"[General]\nOther=1", b"[General]\nOther=1\n[FdoSecrets]\nEnabled=true\n")

    def test_windows_line_endings(self):
        self.assert_change(b"[FdoSecrets]\r\nEnabled=false\r\nOther=1\r\n", b"[FdoSecrets]\r\nEnabled=true\r\nOther=1\r\n")

    def test_already_on_is_not_written(self):
        self.file.write_bytes(BEFORE + b"[FdoSecrets]\nEnabled=true\n" + AFTER)
        before = self.file.stat()
        self.assertEqual(self.run_script().returncode, 0)
        after = self.file.stat()
        self.assertEqual((before.st_ino, before.st_mtime_ns), (after.st_ino, after.st_mtime_ns))

    # Files ------------------------------------------------------------------------------------------------------------------------------------------

    def test_missing_or_empty_file(self):
        self.assert_change(b"", b"[FdoSecrets]\nEnabled=true\n")
        self.file.unlink()
        self.assertEqual(self.run_script().returncode, 0)
        self.assertEqual(self.file.read_bytes(), b"[FdoSecrets]\nEnabled=true\n")
        self.assertEqual(self.file.stat().st_mode & 0o777, 0o600)

    def test_missing_folder(self):
        self.file = self.file.parent / "keepassxc" / "keepassxc.ini"
        self.assertEqual(self.run_script().returncode, 0)
        self.assertEqual(self.file.read_bytes(), b"[FdoSecrets]\nEnabled=true\n")

    def test_folder_that_cannot_be_written(self):
        self.file.write_bytes(BEFORE)
        self.file.parent.chmod(0o500)
        self.addCleanup(self.file.parent.chmod, 0o700)
        result = self.run_script()
        self.assertEqual(result.returncode, 1)
        self.assertIn(b"left as they are", result.stderr)
        self.assertNotIn(SECRET, result.stdout + result.stderr)
        self.assertEqual(self.file.read_bytes(), BEFORE)


if __name__ == "__main__":
    unittest.main(verbosity=2)
