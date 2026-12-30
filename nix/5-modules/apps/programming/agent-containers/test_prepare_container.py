"""Tests what a container is given to see, with real mounts of folders made for the run.

Needs root and mounts of its own: sudo unshare --mount python3 -B test_prepare_container.py
"""

import contextlib
import io
import os
import shutil
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import prepare_container as preparation

RANGE_START = 983040000
OWNER = {"uid": 1000, "gid": 999}
SECRET = "made-up secret of the host"


@unittest.skipUnless(os.getuid() == 0 and os.readlink("/proc/self/ns/mnt") != os.readlink("/proc/1/ns/mnt"), "needs root and mounts of its own")
class Preparation(unittest.TestCase):
    def setUp(self):
        self.folder = Path(os.path.realpath(tempfile.mkdtemp()))
        self.addCleanup(shutil.rmtree, self.folder)
        self.work = Path(tempfile.mkdtemp(dir="/run"))
        for name in ("window", "host"):
            (self.folder / name).mkdir()
        (self.folder / "host/key").write_text(SECRET, encoding="utf-8")
        (self.folder / "host/keys").mkdir()
        (self.folder / "host/keys/key").write_text(SECRET, encoding="utf-8")
        self.settings = {
            "owner": OWNER,
            "userRangeStart": RANGE_START,
            "home": "/home/beatlink",
            "homeSource": str(self.folder / "kept/home/beatlink"),
            "readOnlyInHome": [],
            "projects": [],
            "hiddenNames": [".env", "dev-data"],
            "windowFolder": str(self.folder / "window"),
            "windowTarget": "/run/window",
            "credentials": {},
        }
        self.addCleanup(self.unmount)

    def unmount(self):
        """Takes down this test's mounts, so that removing its folders removes nothing through them."""
        for line in reversed(Path("/proc/self/mountinfo").read_text(encoding="utf-8").splitlines()):
            if line.split()[4].startswith(str(self.work)):
                preparation.subprocess.run(["umount", line.split()[4]], check=True)
        shutil.rmtree(self.work)

    # Helpers ----------------------------------------------------------------------------------------------------------------------------------------

    def project(self, name, *, repository=True):
        """Makes a project folder and lists it."""
        path = self.folder / name
        path.mkdir()
        if repository:
            (path / ".git/hooks").mkdir(parents=True)
            (path / ".git/config").write_text("settings", encoding="utf-8")
        self.settings["projects"].append(str(path))
        return path

    def prepare(self):
        """Prepares the container, and returns the mounts by destination, the flags and the warnings."""
        for path in (self.folder, *self.folder.rglob("*")):
            os.chown(path, OWNER["uid"], OWNER["gid"], follow_symlinks=False)
        warnings = io.StringIO()
        with contextlib.redirect_stderr(warnings):
            flags = preparation.prepare(self.settings, self.work)
        shared = {}
        for flag in flags:
            if flag.startswith("--bind"):
                source, destination = flag.split("=", 1)[1].split(":", 1)
                shared[destination] = Path(source)
        return shared, flags, warnings.getvalue()

    def assert_read_only(self, path):
        self.assertTrue(os.statvfs(path).f_flag & os.ST_RDONLY, path)

    def assert_no_secret(self):
        """Reads every file that was mounted, as the container would find it."""
        for path in (self.work / "mounts").rglob("*"):
            if path.is_file() and not path.is_symlink():
                self.assertNotIn(SECRET, path.read_text(encoding="utf-8"), path)

    # Ordinary folders -------------------------------------------------------------------------------------------------------------------------------

    def test_a_project_is_writable_and_its_git_settings_are_not(self):
        project = self.project("with space: and colon")
        shared, _, warnings = self.prepare()
        tree = shared[str(project)]
        self.assertEqual(warnings, "")
        self.assertFalse(os.statvfs(tree / ".git").f_flag & os.ST_RDONLY)
        self.assertIn(f"{tree}/.git", [line.split()[4] for line in Path("/proc/self/mountinfo").read_text(encoding="utf-8").splitlines()])
        self.assertEqual((tree / ".git/config").read_text(encoding="utf-8"), "settings")
        for name in ("config", "hooks"):
            self.assert_read_only(tree / ".git" / name)

    def test_the_owner_is_mapped_both_ways(self):
        project = self.project("one")
        shared, _, _ = self.prepare()
        tree = shared[str(project)]
        inside = (RANGE_START + OWNER["uid"], RANGE_START + OWNER["gid"])
        for path in (tree, tree / ".git", tree / ".git/config", shared["/home/beatlink"], shared["/run/window"]):
            self.assertEqual((path.stat().st_uid, path.stat().st_gid), inside, path)
        opened = os.open(tree, os.O_PATH)
        child = os.fork()
        if child == 0:
            status = 1
            with contextlib.suppress(OSError):
                os.setgroups([])
                os.setgid(inside[1])
                os.setuid(inside[0])
                os.close(os.open("new", os.O_CREAT, dir_fd=opened))
                status = 0
            os._exit(status)
        os.close(opened)
        self.assertEqual(os.waitpid(child, 0)[1], 0)
        self.assertEqual(((project / "new").stat().st_uid, (project / "new").stat().st_gid), (OWNER["uid"], OWNER["gid"]))

    def test_missing_folders_are_left_out(self):
        self.settings["projects"].append(str(self.folder / "missing"))
        shared, _, warnings = self.prepare()
        self.assertNotIn(str(self.folder / "missing"), shared)
        self.assertIn("no such folder", warnings)

    def test_a_missing_hooks_folder_is_made(self):
        project = self.project("bare")
        (project / ".git/hooks").rmdir()
        shared, _, _ = self.prepare()
        self.assert_read_only(shared[str(project)] / ".git/hooks")
        self.assertEqual((project / ".git/hooks").stat().st_uid, OWNER["uid"])

    def test_names_that_hold_credentials_are_covered(self):
        project = self.project("app")
        for name in ("deep:er", "node_modules"):
            (project / name / "dev-data").mkdir(parents=True)
            (project / name / ".env").write_text("value", encoding="utf-8")
            (project / name / "dev-data/database").touch()
        (project / ".env.example").write_text("value", encoding="utf-8")
        shared, flags, _ = self.prepare()
        tree = shared[str(project)]
        self.assertEqual((tree / "deep:er/.env").read_text(encoding="utf-8"), "")
        self.assertEqual(os.listdir(tree / "deep:er/dev-data"), [])
        self.assert_read_only(tree / "deep:er/.env")
        self.assertEqual((tree / ".env.example").read_text(encoding="utf-8"), "value")
        self.assertFalse([flag for flag in flags if "deep" in flag])

    def test_the_home_holds_the_read_only_files(self):
        self.settings["readOnlyInHome"] = [
            {"source": str(self.folder / "host/key"), "target": ".claude/CLAUDE.md"},
            {"source": str(self.folder / "host/keys"), "target": ".claude/agents"},
            {"source": str(self.folder / "host/missing"), "target": ".claude/missing"},
        ]
        shared, _, _ = self.prepare()
        home = shared["/home/beatlink"]
        self.assertEqual((home / ".claude/CLAUDE.md").read_text(encoding="utf-8"), SECRET)
        self.assert_read_only(home / ".claude/CLAUDE.md")
        self.assert_read_only(home / ".claude/agents")
        self.assertEqual(sorted(os.listdir(home / ".claude")), ["CLAUDE.md", "agents"])

    def test_the_window_folder_is_read_only(self):
        shared, _, _ = self.prepare()
        self.assert_read_only(shared["/run/window"])

    def test_nothing_starts_without_a_window(self):
        (self.folder / "window").rmdir()
        with self.assertRaises(preparation.Refused):
            self.prepare()

    def test_credentials_are_passed_by_path(self):
        self.settings["credentials"] = {"signing_key": "/run/example/key"}
        self.assertIn("--load-credential=signing_key:/run/example/key", self.prepare()[1])

    # Planted links ----------------------------------------------------------------------------------------------------------------------------------

    def test_links_among_gits_files_leave_the_project_out(self):
        for name, target in (("config.worktree", "key"), ("config", "key"), ("hooks", "keys"), ("", "keys")):
            project = self.project(f"evil {name}")
            planted = project / ".git" / name
            if planted.is_dir():
                shutil.rmtree(planted)
            else:
                planted.unlink(missing_ok=True)
            planted.symlink_to(self.folder / "host" / target)
        shared, _, warnings = self.prepare()
        self.assertFalse([destination for destination in shared if "evil" in destination])
        self.assertEqual(warnings.count("symbolic link"), 4)
        self.assert_no_secret()

    def test_things_of_another_kind_among_gits_files_leave_the_project_out(self):
        project = self.project("evil")
        (project / ".git/config.worktree").mkdir()
        shared, _, _ = self.prepare()
        self.assertNotIn(str(project), shared)

    def test_a_project_or_a_folder_above_it_that_is_a_link_is_left_out(self):
        (self.folder / "link").symlink_to(self.folder / "host")
        self.settings["projects"] += [str(self.folder / "link"), str(self.folder / "link/keys")]
        shared, _, _ = self.prepare()
        self.assertEqual(set(shared), {"/run/window", "/home/beatlink"})

    def test_a_link_with_a_hidden_name_is_left_as_a_link(self):
        project = self.project("app")
        (project / ".env").symlink_to(self.folder / "host/key")
        (project / "dev-data").symlink_to(self.folder / "host/keys")
        shared, _, _ = self.prepare()
        self.assertTrue((shared[str(project)] / ".env").is_symlink())
        self.assertTrue((shared[str(project)] / "dev-data").is_symlink())
        self.assert_no_secret()

    def test_a_link_swapped_in_after_the_search_covers_nothing_outside(self):
        project = self.project("app")
        (project / "sub").mkdir()
        (project / "sub/key").touch()
        (project / "sub").rename(project / "moved")
        (project / "sub").symlink_to(self.folder / "host")
        self.addCleanup(setattr, preparation, "names_to_hide", preparation.names_to_hide)
        preparation.names_to_hide = lambda *_: [(Path("sub/key"), False)]
        shared, _, _ = self.prepare()
        self.assertNotIn(str(project), shared)
        self.assertEqual((self.folder / "host/key").read_text(encoding="utf-8"), SECRET)

    def test_a_file_swapped_after_it_was_opened_is_not_followed(self):
        config = self.folder / "config"
        config.write_text("settings", encoding="utf-8")
        opened = preparation.open_path(config)
        config.unlink()
        config.symlink_to(self.folder / "host/key")
        with contextlib.suppress(OSError, preparation.subprocess.CalledProcessError):
            preparation.mount(opened, self.work / "mounts/swapped")
        os.close(opened)
        self.assert_no_secret()

    def test_links_in_the_home_are_refused(self):
        self.settings["readOnlyInHome"] = [{"source": str(self.folder / "host/key"), "target": ".claude/CLAUDE.md"}]
        for link in (".claude", ".claude/CLAUDE.md"):
            with self.subTest(link=link):
                self.settings["homeSource"] = str(self.folder / f"kept{link.count('/')}/home/beatlink")
                planted = Path(self.settings["homeSource"]) / link
                planted.parent.mkdir(parents=True)
                planted.symlink_to(self.folder / "host/keys")
                before = sorted(os.listdir(self.folder / "host/keys"))
                with self.assertRaises(preparation.Refused):
                    self.prepare()
                self.assertEqual(sorted(os.listdir(self.folder / "host/keys")), before)
                self.unmount()
                self.work.mkdir()

    def test_a_link_for_the_window_folder_is_refused(self):
        (self.folder / "window").rmdir()
        (self.folder / "window").symlink_to(self.folder / "host/keys")
        with self.assertRaises(preparation.Refused):
            self.prepare()


class ProjectLists(unittest.TestCase):
    """Runs without root: the mounts are left out, and only which folders reach share_project is checked."""

    def setUp(self):
        self.folder = Path(os.path.realpath(tempfile.mkdtemp()))
        self.addCleanup(shutil.rmtree, self.folder)
        self.private_file = self.folder / "lists/agents.folders"
        self.private_file.parent.mkdir()
        self.temporary_file = self.folder / "agents.shares"
        self.settings = {
            "owner": {"uid": os.getuid(), "gid": os.getgid()},
            "projects": ["/example/public"],
            "privateProjectsFile": str(self.private_file),
            "extraProjectsFile": str(self.temporary_file),
            "credentials": {},
        }

    def shared(self):
        """Prepares the container without mounts, and returns the folders it shares and the warnings."""
        warnings = io.StringIO()
        left_out = dict.fromkeys(("Mounts", "share_window", "share_home", "share_project"), mock.DEFAULT)
        with (
            tempfile.TemporaryDirectory() as work_folder,
            mock.patch.multiple(preparation, **left_out) as replaced,
            contextlib.redirect_stderr(warnings),
        ):
            replaced["Mounts"].return_value.flags = []
            preparation.prepare(self.settings, Path(work_folder))
        return [call.args[1] for call in replaced["share_project"].call_args_list], warnings.getvalue()

    def test_folders_of_the_private_file_are_shared(self):
        self.private_file.write_text("# a note\n/example/private\n\n  /example/with space  \nrelative\n", encoding="utf-8")
        self.assertEqual(self.shared(), (["/example/public", "/example/private", "/example/with space"], ""))

    def test_a_folder_in_several_lists_is_shared_once(self):
        self.private_file.write_text("/example/public/\n/example/private\n//example/private\n", encoding="utf-8")
        self.temporary_file.write_text("/example/private\n/example/public\n/example/temporary\n", encoding="utf-8")
        self.assertEqual(self.shared(), (["/example/public", "/example/private", "/example/temporary"], ""))

    def test_missing_files_are_fine(self):
        self.private_file.parent.rmdir()
        self.assertEqual(self.shared(), (["/example/public"], ""))

    def test_a_link_for_the_private_file_is_refused(self):
        (self.folder / "planted").write_text("/example/private\n", encoding="utf-8")
        self.private_file.symlink_to(self.folder / "planted")
        shared, warnings = self.shared()
        self.assertEqual(shared, ["/example/public"])
        self.assertIn("symbolic link", warnings)

    def test_a_private_file_of_another_account_is_refused(self):
        self.private_file.write_text("/example/private\n", encoding="utf-8")
        self.settings["owner"]["uid"] += 1
        shared, warnings = self.shared()
        self.assertEqual(shared, ["/example/public"])
        self.assertIn("not the owner's", warnings)

    def test_a_folder_in_the_place_of_the_private_file_is_refused(self):
        self.private_file.mkdir()
        shared, warnings = self.shared()
        self.assertEqual(shared, ["/example/public"])
        self.assertIn("not an ordinary file", warnings)

    def test_folders_that_hold_the_private_file_are_left_out(self):
        self.settings["projects"].append(str(self.folder))
        self.private_file.write_text(f"{self.private_file.parent}\n/\n/example/private\n", encoding="utf-8")
        shared, warnings = self.shared()
        self.assertEqual(shared, ["/example/public", "/example/private"])
        self.assertEqual(warnings.count("it holds a list"), 3)

    def test_folders_that_hold_the_temporary_file_are_left_out(self):
        self.temporary_file = self.folder / "window/agents.shares"
        self.temporary_file.parent.mkdir()
        self.settings["extraProjectsFile"] = str(self.temporary_file)
        self.temporary_file.write_text(f"{self.temporary_file.parent}\n/example/temporary\n", encoding="utf-8")
        shared, warnings = self.shared()
        self.assertEqual(shared, ["/example/public", "/example/temporary"])
        self.assertEqual(warnings.count("it holds a list"), 1)

    def test_folders_that_hold_the_installations_file_are_left_out(self):
        self.settings["privateInstallationsFile"] = "/example/tokens/agents.installations"
        self.private_file.write_text("/example/tokens\n/example/private\n", encoding="utf-8")
        shared, warnings = self.shared()
        self.assertEqual(shared, ["/example/public", "/example/private"])
        self.assertEqual(warnings.count("it holds a list"), 1)

    def test_a_list_that_is_not_utf_8_is_skipped(self):
        for list_file in (self.private_file, self.temporary_file):
            with self.subTest(list_file=list_file.name):
                list_file.write_bytes(b"/example/private\n/example/\xff\n")
                shared, warnings = self.shared()
                self.assertEqual(shared, ["/example/public"])
                self.assertIn(f"skipped, {list_file}: ", warnings)
                list_file.unlink()

    def test_names_that_systemd_nspawn_misreads_are_left_out(self):
        self.private_file.write_text("/example/a:b\n/example/a\\b\n/example/private\n", encoding="utf-8")
        shared, warnings = self.shared()
        self.assertEqual(shared, ["/example/public", "/example/private"])
        self.assertEqual(warnings.count("skipped"), 2)

    def test_names_with_a_nul_are_left_out(self):
        for list_file in (self.private_file, self.temporary_file):
            with self.subTest(list_file=list_file.name):
                list_file.write_text("/example/a\0b\n/example/private\n", encoding="utf-8")
                shared, warnings = self.shared()
                self.assertEqual(shared, ["/example/public", "/example/private"])
                self.assertEqual(warnings, "skipped, a colon, a backslash or a NUL in its name: /example/a\\x00b\n")
                list_file.unlink()

    def test_warnings_spell_out_control_characters(self):
        self.private_file.write_text("/example/é:\x1b[2J\u2028end\n", encoding="utf-8")
        self.assertTrue(self.shared()[1].endswith("/example/é:\\x1b[2J\\u2028end\n"))


class Compositor(unittest.TestCase):
    def test_the_settings_replace_every_default_and_run_nothing(self):
        window = Path(preparation.__file__).parent / "window"
        settings, menu = (window / "rc.xml").read_text(encoding="utf-8"), (window / "menu.xml").read_text(encoding="utf-8")
        for text in (settings, menu):
            for forbidden in ("Execute", "execute=", "<default", "<prompt", "pipemenu"):
                self.assertNotIn(forbidden, text)
        for needed in ("<keybind ", "<mousebind "):
            self.assertIn(needed, settings)
        for needed in ('id="root-menu"', 'id="client-menu"'):
            self.assertIn(needed, menu)


if __name__ == "__main__":
    unittest.main()
