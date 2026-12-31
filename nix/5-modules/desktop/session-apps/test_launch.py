"""Tests the launcher against a made-up app, service manager and socket: python3 -B test_launch.py"""

import os
import shutil
import socket
import subprocess
import tempfile
import threading
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("launch.sh")
BASH = shutil.which("bash")

SYSTEMCTL = """#!{bash}
echo "$*" >>"$TEST_FOLDER/systemctl.log"
case "$2" in
    is-active) [[ -e "$TEST_FOLDER/active" ]] ;;
    start) [[ ! -e "$TEST_FOLDER/broken" ]] && touch "$TEST_FOLDER/active" ;;
esac
"""
# Stands in for socat -u /dev/null UNIX-CONNECT:<path>, and says what it connected to.
SOCAT = """#!{python} -I
import socket, sys
socket.socket(socket.AF_UNIX).connect(sys.argv[3].removeprefix("UNIX-CONNECT:"))
"""
NOTIFY_SEND = """#!{bash}
printf '%s\\n' "$@" >>"$TEST_FOLDER/notifications.log"
"""
APP = """#!{bash}
printf '%s\\n' run "$@" >>"$TEST_FOLDER/app.log"
printf '%s\\n' "$TMPDIR" "$APP_SETTINGS" >>"$TEST_FOLDER/environment.log"
"""
WRAPPER = """#!{bash}
unit=app.service
description="Example app"
command="$TEST_FOLDER/real/app"
socket="$TEST_FOLDER/app.socket"
environment=("TMPDIR=$TEST_FOLDER" "APP_SETTINGS=/fixed settings.ini")
print_options=(--help --version)
running_options=(--lock)
separate_options=(--config)
source {script}
"""


class LaunchTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(prefix="session-apps-")
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name).resolve()
        self.connections = 0
        self.write_program("bin/systemctl", SYSTEMCTL)
        self.write_program("bin/socat", SOCAT)
        self.write_program("bin/notify-send", NOTIFY_SEND)
        self.write_program("bin/app", WRAPPER)
        self.write_program("real/app", APP)

    # Helpers ----------------------------------------------------------------------------------------------------------------------------------------

    def write_program(self, name, text):
        path = self.folder / name
        path.parent.mkdir(exist_ok=True)
        path.write_text(text.format(bash=BASH, python=shutil.which("python3"), script=SCRIPT))
        path.chmod(0o755)

    def set_active(self):
        (self.folder / "active").touch()

    def listen(self):
        """Answers on the app's socket, counting the connections, until the test ends."""
        server = socket.socket(socket.AF_UNIX)
        server.bind(str(self.folder / "app.socket"))
        server.listen()

        def accept():
            while True:
                try:
                    connection = server.accept()[0]
                except OSError:
                    return
                connection.close()
                self.connections += 1

        thread = threading.Thread(target=accept, daemon=True)
        thread.start()

        def stop():
            server.shutdown(socket.SHUT_RDWR)
            thread.join()
            server.close()

        self.addCleanup(stop)

    def launch(self, *arguments, **variables):
        """Runs the app's command by name, the way a terminal does, with the variables set in its shell."""
        environment = {**os.environ, **variables, "PATH": f"{self.folder}/bin:{os.environ['PATH']}", "TEST_FOLDER": str(self.folder)}
        return subprocess.run(
            ["app", *arguments], executable=self.folder / "bin/app", env=environment, cwd=self.folder, capture_output=True, text=True, timeout=30
        )

    def log(self, name):
        path = self.folder / f"{name}.log"
        return path.read_text().splitlines() if path.exists() else []

    def assert_failed_without_a_copy(self, result, message):
        self.assertEqual(result.returncode, 1)
        self.assertIn(message, result.stderr)
        self.assertIn(message, "\n".join(self.log("notifications")))
        self.assertEqual(self.log("app"), [])

    # Without arguments ------------------------------------------------------------------------------------------------------------------------------

    def test_active_and_answering(self):
        self.set_active()
        self.listen()
        self.assertEqual(self.launch().returncode, 0)
        self.assertEqual((self.connections, self.log("app")), (1, []))
        self.assertEqual(self.log("systemctl"), ["--user is-active --quiet app.service"])

    def test_active_and_answering_late(self):
        self.set_active()
        timer = threading.Timer(1.5, self.listen)
        timer.start()
        self.addCleanup(timer.join)
        self.assertEqual(self.launch().returncode, 0)
        self.assertEqual((self.connections, self.log("app")), (1, []))

    def test_active_and_never_answering(self):
        self.set_active()
        self.assert_failed_without_a_copy(self.launch(), "does not answer")

    def test_service_down(self):
        self.listen()
        self.assertEqual(self.launch().returncode, 0)
        self.assertEqual(self.log("systemctl")[1:], ["--user start app.service"])
        self.assertEqual((self.connections, self.log("app")), (1, []))

    def test_service_that_cannot_start(self):
        (self.folder / "broken").touch()
        self.assert_failed_without_a_copy(self.launch(), "could not be started")

    # Files ------------------------------------------------------------------------------------------------------------------------------------------

    def test_files_are_handed_over_by_full_path(self):
        self.set_active()
        self.listen()
        for name in ["my database.kdbx", "--help"]:
            (self.folder / name).touch()
        self.assertEqual(self.launch("my database.kdbx", "/absent.kdbx", "--", "--help").returncode, 0)
        self.assertEqual(self.log("app"), ["run", f"{self.folder}/my database.kdbx", "/absent.kdbx", "--", f"{self.folder}/--help"])
        self.assertEqual(self.connections, 1)

    def test_file_when_never_answering(self):
        self.set_active()
        self.assert_failed_without_a_copy(self.launch("/example.kdbx"), "does not answer")

    # Environment ------------------------------------------------------------------------------------------------------------------------------------

    def test_variables_of_the_caller_do_not_reach_the_binary(self):
        self.set_active()
        self.listen()
        self.assertEqual(self.launch("/example.kdbx", TMPDIR="/elsewhere", APP_SETTINGS="/other.ini").returncode, 0)
        self.assertEqual(self.launch("--help", TMPDIR="/elsewhere").returncode, 0)
        self.assertEqual(self.log("environment"), [str(self.folder), "/fixed settings.ini"] * 2)

    # Options ----------------------------------------------------------------------------------------------------------------------------------------

    def test_print_options_go_straight_to_the_binary(self):
        for option in ["--help", "--version"]:
            self.assertEqual(self.launch(option).returncode, 0)
        self.assertEqual(self.log("app"), ["run", "--help", "run", "--version"])
        self.assertEqual(self.log("systemctl"), [])

    def test_running_options_do_not_start_the_service(self):
        self.assertEqual(self.launch("--lock").returncode, 0)
        self.assertEqual(self.log("app"), ["run", "--lock"])
        self.assertEqual(self.log("systemctl"), ["--user is-active --quiet app.service"])

    def test_running_options_reach_the_running_copy(self):
        self.set_active()
        self.listen()
        self.assertEqual(self.launch("--lock").returncode, 0)
        self.assertEqual((self.connections, self.log("app")), (1, ["run", "--lock"]))

    def test_running_options_when_never_answering(self):
        self.set_active()
        self.assert_failed_without_a_copy(self.launch("--lock"), "does not answer")

    def test_separate_options_are_refused(self):
        self.set_active()
        self.listen()
        for arguments in [["--config", "/x.ini"], ["--config=/x.ini"], ["--config", "/x.ini", "--lock"], ["--lock", "--config=/x.ini"]]:
            with self.subTest(arguments):
                self.assert_failed_without_a_copy(self.launch(*arguments), "separate copy")
        self.assertEqual((self.connections, self.log("systemctl")), (0, []))


if __name__ == "__main__":
    unittest.main(verbosity=2)
