"""Tests the renewal of a container's GitHub tokens, with a throwaway key and a GitHub of its own on this computer.

Needs openssl: nix shell nixpkgs#openssl --command python3 -B test_mint_github_tokens.py
"""

import base64
import contextlib
import http.client
import http.server
import io
import json
import os
import shutil
import subprocess
import tempfile
import threading
import time
import unittest
from pathlib import Path
from unittest import mock

import mint_github_tokens as minting

APP_ID = 1234
PUBLIC_NUMBER, SECOND_NUMBER, PRIVATE_NUMBER = 11, 22, 12345678


class FakeGitHub(http.server.BaseHTTPRequestHandler):
    """Answers each installation's requests with the next of its answers, then goes on with the last."""

    def do_POST(self):
        installation = int(self.path.split("/")[3])
        self.server.requests.append((installation, self.path, self.headers["Authorization"]))
        answers = self.server.answers.get(installation, [(201, {"token": f"made-up-token-{installation}"})])
        status, answer = answers.pop(0) if len(answers) > 1 else answers[0]
        self.send_response(status)
        self.end_headers()
        self.wfile.write(answer if isinstance(answer, bytes) else json.dumps(answer).encode())

    def log_message(self, *_):
        """Keeps the test's output clean."""


class Renewal(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.key_folder = Path(tempfile.mkdtemp())
        cls.addClassCleanup(shutil.rmtree, cls.key_folder)
        cls.key = cls.key_folder / "key"
        command = ["openssl", "genpkey", "-quiet", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:2048", "-out", cls.key]
        subprocess.run(command, check=True)

    def setUp(self):
        self.root = Path(os.path.realpath(tempfile.mkdtemp()))
        self.addCleanup(shutil.rmtree, self.root)
        self.folder = self.root / "tokens"
        self.private_file = self.root / "agents.installations"
        self.settings = {
            "appId": APP_ID,
            "owner": {"uid": os.getuid(), "gid": os.getgid()},
            "folder": str(self.folder),
            "installations": {"Public-One": PUBLIC_NUMBER, "public-two": SECOND_NUMBER},
            "privateInstallationsFile": str(self.private_file),
        }
        self.github = http.server.HTTPServer(("127.0.0.1", 0), FakeGitHub)
        self.github.requests, self.github.answers = [], {}
        thread = threading.Thread(target=self.github.serve_forever, kwargs={"poll_interval": 0.01})
        thread.start()
        self.addCleanup(self.github.server_close)
        self.addCleanup(thread.join)
        self.addCleanup(self.github.shutdown)

    # Helpers ----------------------------------------------------------------------------------------------------------------------------------------

    def renew(self):
        """Renews the tokens without waiting, and returns the result and the warnings, which never hold a token or a private name."""

        def connect(host, timeout):
            self.assertEqual(host, "api.github.com")
            return http.client.HTTPConnection("127.0.0.1", self.github.server_port, timeout=timeout)

        warnings = io.StringIO()
        with (
            mock.patch.object(minting.http.client, "HTTPSConnection", connect),
            mock.patch.object(minting.time, "sleep"),
            contextlib.redirect_stderr(warnings),
        ):
            succeeded = minting.renew(self.settings, self.key)
        for private in ("made-up-token", "example-org", str(PRIVATE_NUMBER)):
            self.assertNotIn(private, warnings.getvalue())
        return succeeded, warnings.getvalue()

    def tokens(self):
        """Returns the text of every file in the token folder by name."""
        return {path.name: path.read_text(encoding="utf-8") for path in self.folder.iterdir()}

    def expected(self, *extra):
        """Returns the tokens of both public entries, and of the private one when it is named."""
        numbers = {"public-one": PUBLIC_NUMBER, "public-two": SECOND_NUMBER} | dict.fromkeys(extra, PRIVATE_NUMBER)
        return {owner: f"made-up-token-{number}\n" for owner, number in numbers.items()}

    def keep_token(self, name, *, age_in_minutes):
        """Leaves a token behind as an earlier run would have."""
        self.folder.mkdir(exist_ok=True)
        path = self.folder / name
        path.write_text("made-up-token-earlier\n", encoding="utf-8")
        made = time.time() - age_in_minutes * 60
        os.utime(path, (made, made))

    # Entries ----------------------------------------------------------------------------------------------------------------------------------------

    def test_a_missing_file_is_silent(self):
        self.assertEqual(self.renew(), (True, ""))
        self.assertEqual(self.tokens(), self.expected())

    def test_public_and_private_entries_get_tokens(self):
        self.private_file.write_text(f"# a note\n\n  Example-Org \t {PRIVATE_NUMBER}  \r\n", encoding="utf-8")
        self.assertEqual(self.renew(), (True, ""))
        self.assertEqual(self.tokens(), self.expected("example-org"))
        self.assertEqual({path.stat().st_mode & 0o777 for path in self.folder.iterdir()}, {0o444})

    def test_malformed_lines_stop_no_other_entry(self):
        malformed = (
            "example-org",
            "example-org number",
            f"example-org {PRIVATE_NUMBER} more",
            f"example-org -{PRIVATE_NUMBER}",
            "example-org 0",
            "example-org ١٢",
            f"example_org {PRIVATE_NUMBER}",
            f"-example-org {PRIVATE_NUMBER}",
            f"../example-org {PRIVATE_NUMBER}",
            f"$(touch${{IFS}}{self.root}/run) {PRIVATE_NUMBER}",
            f"exämple {PRIVATE_NUMBER}",
            f"{'a' * 40} {PRIVATE_NUMBER}",
            f"example-org\0 {PRIVATE_NUMBER}",
        )
        for line in malformed:
            with self.subTest(line=line):
                self.private_file.write_text(f"{line}\nexample-other {PRIVATE_NUMBER}\n", encoding="utf-8")
                succeeded, warnings = self.renew()
                self.assertFalse(succeeded)
                self.assertEqual(warnings.count("\n"), 1)
                self.assertIn(f"line 1 of {self.private_file}: ", warnings)
                self.assertEqual(self.tokens(), self.expected("example-other"))
        self.assertFalse((self.root / "run").exists())

    def test_a_private_line_cannot_replace_another_entry(self):
        self.private_file.write_text(f"PUBLIC-one 99\nexample-org {PRIVATE_NUMBER}\nExample-org 99\n", encoding="utf-8")
        succeeded, warnings = self.renew()
        self.assertFalse(succeeded)
        self.assertIn("line 1 of", warnings)
        self.assertIn("line 3 of", warnings)
        self.assertEqual(self.tokens(), self.expected("example-org"))

    def test_a_file_that_is_not_the_owners_own_is_refused_whole(self):
        def make_link():
            (self.root / "planted").write_text(f"example-org {PRIVATE_NUMBER}\n", encoding="utf-8")
            self.private_file.symlink_to(self.root / "planted")

        def make_file_of_another_account():
            self.private_file.write_text(f"example-org {PRIVATE_NUMBER}\n", encoding="utf-8")
            self.settings["owner"]["uid"] += 1

        cases = {
            "symbolic link": make_link,
            "not an ordinary file": self.private_file.mkdir,
            "can't decode": lambda: self.private_file.write_bytes(f"example-org {PRIVATE_NUMBER}\n\xff".encode("latin-1")),
            "not the owner's": make_file_of_another_account,
        }
        for reason, make in cases.items():
            with self.subTest(reason=reason):
                make()
                self.keep_token("example-org", age_in_minutes=30)
                succeeded, warnings = self.renew()
                self.assertFalse(succeeded)
                self.assertIn(reason, warnings)
                self.assertEqual(self.tokens(), self.expected() | {"example-org": "made-up-token-earlier\n"})
                if self.private_file.is_dir() and not self.private_file.is_symlink():
                    self.private_file.rmdir()
                else:
                    self.private_file.unlink()

    # GitHub -----------------------------------------------------------------------------------------------------------------------------------------

    def test_refused_entries_stop_no_other_and_are_not_retried(self):
        self.private_file.write_text(f"example-org {PRIVATE_NUMBER}\nexample-other 33\n", encoding="utf-8")
        self.github.answers = {number: [(404, {"message": "made-up-token"})] for number in (PUBLIC_NUMBER, PRIVATE_NUMBER)}
        succeeded, warnings = self.renew()
        self.assertFalse(succeeded)
        self.assertIn("no new token, Public-One: ", warnings)
        self.assertIn(f"no new token, line 1 of {self.private_file}: GitHub refused it with status 404", warnings)
        self.assertEqual(self.tokens(), {"public-two": "made-up-token-22\n", "example-other": "made-up-token-33\n"})
        self.assertEqual(len(self.github.requests), 4)

    def test_a_passing_failure_is_retried_after_the_others(self):
        good = (201, {"token": f"made-up-token-{PUBLIC_NUMBER}"})
        self.github.answers = {PUBLIC_NUMBER: [(502, b""), good]}
        self.assertEqual(self.renew(), (True, ""))
        self.assertEqual([request[0] for request in self.github.requests], [PUBLIC_NUMBER, SECOND_NUMBER, PUBLIC_NUMBER])
        self.assertEqual(self.tokens(), self.expected())

    def test_answers_without_a_usable_token_are_failures(self):
        self.private_file.write_text(f"example-org {PRIVATE_NUMBER}\n", encoding="utf-8")
        redirect_or_nonsense = [(302, b""), (201, b"made-up-token"), (201, []), (201, {}), (201, {"token": "made-up-token\nsecond line"})]
        for answer in redirect_or_nonsense:
            with self.subTest(answer=answer):
                self.github.requests.clear()
                self.github.answers = {PRIVATE_NUMBER: [answer]}
                succeeded, warnings = self.renew()
                self.assertFalse(succeeded)
                self.assertEqual(warnings.count("no new token"), 1)
                self.assertEqual(self.tokens(), self.expected())
                self.assertEqual(len(self.github.requests), 2 + len(minting.PAUSES_IN_SECONDS))

    def test_a_file_that_cannot_be_written_is_reported_without_its_name(self):
        self.private_file.write_text(f"example-org {PRIVATE_NUMBER}\n", encoding="utf-8")
        full = OSError(28, "No space left on device", str(self.folder / ".example-org"))
        with mock.patch.object(minting, "write_token", side_effect=full):
            succeeded, warnings = self.renew()
        self.assertFalse(succeeded)
        self.assertEqual(warnings.count("No space left on device"), 3)

    def test_requests_are_signed_by_the_app(self):
        self.renew()
        _, path, authorization = self.github.requests[0]
        self.assertEqual(path, f"/app/installations/{PUBLIC_NUMBER}/access_tokens")
        header, claims, signature = authorization.removeprefix("Bearer ").split(".")
        decoded = [base64.urlsafe_b64decode(part + "=" * (-len(part) % 4)) for part in (header, claims, signature)]
        self.assertEqual(json.loads(decoded[0]), {"alg": "RS256", "typ": "JWT"})
        self.assertEqual(json.loads(decoded[1])["iss"], str(APP_ID))
        self.assertAlmostEqual(json.loads(decoded[1])["exp"], time.time() + 540, delta=30)
        (self.root / "signature").write_bytes(decoded[2])
        command = ["openssl", "dgst", "-sha256", "-prverify", self.key, "-signature", self.root / "signature"]
        subprocess.run(command, input=f"{header}.{claims}".encode(), check=True, stdout=subprocess.DEVNULL)

    # Old tokens -------------------------------------------------------------------------------------------------------------------------------------

    def test_the_token_of_a_removed_entry_goes(self):
        for text in (None, f"# example-org {PRIVATE_NUMBER}\n"):
            with self.subTest(text=text):
                if text:
                    self.private_file.write_text(text, encoding="utf-8")
                self.keep_token("example-org", age_in_minutes=1)
                self.keep_token(".example-org", age_in_minutes=1)
                self.assertEqual(self.renew(), (True, ""))
                self.assertEqual(self.tokens(), self.expected())

    def test_a_token_that_was_not_renewed_stays_until_it_expires(self):
        self.github.answers = {PRIVATE_NUMBER: [(404, {})]}
        for line in (f"example-org {PRIVATE_NUMBER}", "example-org mistyped"):
            for age_in_minutes, stays in ((31, True), (61, False)):
                with self.subTest(line=line, age_in_minutes=age_in_minutes):
                    self.private_file.write_text(f"{line}\n", encoding="utf-8")
                    self.keep_token("example-org", age_in_minutes=age_in_minutes)
                    self.assertFalse(self.renew()[0])
                    self.assertEqual("example-org" in self.tokens(), stays)

    def test_the_folder_itself_is_kept(self):
        self.folder.mkdir()
        before = self.folder.stat().st_ino
        self.renew()
        self.renew()
        self.assertEqual(self.folder.stat().st_ino, before)


if __name__ == "__main__":
    unittest.main()
