"""Prepares what a coding agent's container may see: prepare_container.py <settings.json> <flags file>

Runs as root inside the container unit's own mount namespace, so every mount made here ends with the unit. Writes the extra systemd-nspawn
arguments to the flags file, each ended by a NUL.
"""

import ctypes
import fnmatch
import json
import os
import stat
import subprocess
import sys
from pathlib import Path

WORK_FOLDER = Path("/run/agent-container")
# Folders that hold no credentials of the owner's and are too large to walk at every start.
FOLDERS_NOT_SEARCHED = {".git", "node_modules"}

# Python has no functions for these system calls, whose numbers are the same on every architecture in use here.
OPEN_TREE, OPEN_TREE_CLONE = 428, 1
MOVE_MOUNT, MOVE_MOUNT_BETWEEN_DESCRIPTORS = 429, 0x4 | 0x40


class Refused(Exception):
    """The container must not start like this."""


def warn(text):
    """Writes one line to the unit's journal, with control characters spelled out, since a file name may hold any."""
    printable = "".join(character if character.isprintable() else character.encode("unicode_escape", "surrogatepass").decode() for character in text)
    print(printable, file=sys.stderr, flush=True)


# Paths ##############################################################################################################################################


def open_inside(folder, path):
    """Opens a path below an open folder without following a symbolic link anywhere in it."""
    descriptor = os.dup(folder)
    try:
        for name in Path(path).parts:
            if name == "..":
                raise Refused(f"{path} leaves its folder")
            following = os.open(name, os.O_PATH | os.O_NOFOLLOW, dir_fd=descriptor)
            os.close(descriptor)
            descriptor = following
            if stat.S_ISLNK(os.fstat(descriptor).st_mode):
                raise Refused(f"{path} is or passes through a symbolic link")
    except BaseException:
        os.close(descriptor)
        raise
    return descriptor


def open_path(path):
    """Opens an absolute path without following a symbolic link anywhere in it."""
    root = os.open("/", os.O_PATH | os.O_DIRECTORY)
    try:
        return open_inside(root, Path(path).relative_to("/"))
    finally:
        os.close(root)


def expect(descriptor, is_folder, name):
    """Refuses anything but an ordinary file or folder, whichever it should be."""
    mode = os.fstat(descriptor).st_mode
    if not (stat.S_ISDIR(mode) if is_folder else stat.S_ISREG(mode)):
        raise Refused(f"{name} is not {'a folder' if is_folder else 'an ordinary file'}")


def exists_inside(folder, name):
    """Whether a name exists in an open folder, whatever it is."""
    try:
        os.stat(name, dir_fd=folder, follow_symlinks=False)
    except FileNotFoundError:
        return False
    return True


def lines_of_owner(path, uid):
    """Reads the lines of an ordinary file that belongs to an account, without following a link to it."""
    opened = open_path(path)
    try:
        expect(opened, False, path)
        if os.fstat(opened).st_uid != uid:
            raise Refused("it is not the owner's")
        # The descriptor only names the file, so reading needs a second one.
        return Path(f"/proc/self/fd/{opened}").read_text(encoding="utf-8").split("\n")
    finally:
        os.close(opened)


# Mounts #############################################################################################################################################


def mount(source, target, *options):
    """Binds an open file or folder to a new target of the same kind."""
    if stat.S_ISDIR(os.fstat(source).st_mode):
        target.mkdir(parents=True)
    else:
        target.parent.mkdir(parents=True, exist_ok=True)
        target.touch()
    # Without --no-canonicalize, mount turns the descriptor back into a path, which a container may have changed since.
    command = ["mount", "--no-canonicalize", "--bind", "-o", ",".join(("nosuid", "nodev", *options)), "--", f"/proc/self/fd/{source}", target]
    subprocess.run(command, check=True, pass_fds=[source])


def cover(source, place):
    """Puts a copy of the mount at a path over an open file or folder."""
    system = ctypes.CDLL(None, use_errno=True)
    tree = system.syscall(OPEN_TREE, -100, os.fsencode(source), OPEN_TREE_CLONE | os.O_CLOEXEC)
    if tree < 0:
        raise OSError(ctypes.get_errno(), "open_tree failed", str(source))
    try:
        if system.syscall(MOVE_MOUNT, tree, b"", place, b"", MOVE_MOUNT_BETWEEN_DESCRIPTORS) < 0:
            raise OSError(ctypes.get_errno(), "move_mount failed", str(source))
    finally:
        os.close(tree)


class Mounts:
    """Makes the mounts, and collects the systemd-nspawn arguments that name them."""

    def __init__(self, settings, work_folder=WORK_FOLDER):
        self.settings = settings
        self.work_folder = work_folder
        self.flags = []
        self.count = 0
        owner, start = settings["owner"], settings["userRangeStart"]
        # Only the owner exists on both sides: files of any other account show as nobody's, and container root cannot leave files of host root's.
        self.owner_map = f"X-mount.idmap=u:{owner['uid']}:{start + owner['uid']}:1 g:{owner['gid']}:{start + owner['gid']}:1"
        for name in ("empty_folder", "empty_file"):
            source = os.open(work_folder / name, os.O_PATH | os.O_NOFOLLOW)
            mount(source, work_folder / "covers" / name, "ro")
            os.close(source)

    def map_owner(self, source, *, writable):
        """Mounts an open file or folder with the owner's account mapped to the container's, and returns where."""
        self.count += 1
        target = self.work_folder / "mounts" / str(self.count)
        mount(source, target, *([] if writable else ["ro"]), self.owner_map)
        return target

    def give(self, source, destination, *, writable):
        """Shows a prepared mount in the container, with everything mounted inside it."""
        self.flags.append(f"--bind{'' if writable else '-ro'}={source}:{destination}")

    def place(self, source, tree, path, *, writable):
        """Mounts an open file or folder over the same kind of thing inside a prepared mount."""
        is_folder = stat.S_ISDIR(os.fstat(source).st_mode)
        prepared = self.map_owner(source, writable=writable)
        self.cover_inside(prepared, tree, path, is_folder)

    def hide(self, tree, path, is_folder):
        """Covers a file or folder inside a prepared mount with an empty one."""
        self.cover_inside(self.work_folder / "covers" / ("empty_folder" if is_folder else "empty_file"), tree, path, is_folder)

    def cover_inside(self, source, tree, path, is_folder):
        """Puts a mount over a path inside a prepared mount, without following a link in it."""
        root = os.open(tree, os.O_PATH | os.O_DIRECTORY)
        try:
            spot = open_inside(root, path)
        finally:
            os.close(root)
        try:
            expect(spot, is_folder, path)
            cover(source, spot)
        finally:
            os.close(spot)


# Projects ###########################################################################################################################################


def names_to_hide(folder, patterns):
    """Finds the files and folders below an open folder whose names match, as relative paths, without looking inside a match."""
    found = []
    # A link is listed here too, and left alone: what it leads to is only looked up inside the container.
    for parent, folders, files, descriptor in os.fwalk(".", dir_fd=folder):
        for names, is_folder in ((folders, True), (files, False)):
            for name in list(names):
                skipped = is_folder and name in FOLDERS_NOT_SEARCHED
                matches = not skipped and any(fnmatch.fnmatchcase(name, pattern) for pattern in patterns)
                if is_folder and (skipped or matches):
                    folders.remove(name)
                if matches and not stat.S_ISLNK(os.stat(name, dir_fd=descriptor, follow_symlinks=False).st_mode):
                    found.append((Path(parent) / name, is_folder))
    return found


def share_repository(mounts, project, tree):
    """Keeps git's settings and hooks read-only, since the host runs git in the same folder."""
    if not exists_inside(project, ".git"):
        return
    git, owner = open_inside(project, ".git"), mounts.settings["owner"]
    try:
        if stat.S_ISREG(os.fstat(git).st_mode):
            mounts.place(git, tree, ".git", writable=False)
            return
        expect(git, True, ".git")
        if not exists_inside(git, "hooks"):
            os.mkdir("hooks", dir_fd=git)
            os.chown("hooks", owner["uid"], owner["gid"], dir_fd=git, follow_symlinks=False)
        # A mount of its own, or the container could rename the folder and put one with other settings in its place.
        mounts.place(git, tree, ".git", writable=True)
        for name in ("config", "hooks", "config.worktree"):
            if name == "config.worktree" and not exists_inside(git, name):
                continue
            part = open_inside(git, name)
            try:
                expect(part, name == "hooks", f".git/{name}")
                mounts.place(part, tree, f".git/{name}", writable=False)
            finally:
                os.close(part)
    finally:
        os.close(git)


def share_project(mounts, path):
    """Shows one project folder at the path it has on the host, or skips it with a warning."""
    try:
        project = open_path(path)
    except (OSError, Refused):
        warn(f"skipped, no such folder: {path}")
        return
    try:
        expect(project, True, path)
        tree = mounts.map_owner(project, writable=True)
        share_repository(mounts, project, tree)
        for name, is_folder in names_to_hide(project, mounts.settings["hiddenNames"]):
            mounts.hide(tree, name, is_folder)
        mounts.give(tree, path, writable=True)
    except (OSError, Refused, subprocess.CalledProcessError) as error:
        warn(f"skipped, {path}: {error}")
    finally:
        os.close(project)


# Home ###############################################################################################################################################


def make_entry(folder, name, owner, *, is_folder):
    """Makes a file or folder of the owner's in an open folder, unless there is one, and returns it open."""
    if not exists_inside(folder, name):
        if is_folder:
            os.mkdir(name, 0o700, dir_fd=folder)
        else:
            os.close(os.open(name, os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600, dir_fd=folder))
        os.chown(name, owner["uid"], owner["gid"], dir_fd=folder, follow_symlinks=False)
    entry = open_inside(folder, name)
    try:
        expect(entry, is_folder, f"{name} in the container's home")
    except Refused:
        os.close(entry)
        raise
    return entry


def share_home(mounts):
    """Shows the container's own home, and the read-only files placed in it."""
    settings, owner = mounts.settings, mounts.settings["owner"]
    path = Path(settings["homeSource"])
    path.parent.mkdir(parents=True, exist_ok=True)
    parent = open_path(path.parent)
    home = make_entry(parent, path.name, owner, is_folder=True)
    os.close(parent)
    tree = mounts.map_owner(home, writable=True)
    for entry in settings["readOnlyInHome"]:
        try:
            source = open_path(entry["source"])
        except (OSError, Refused):
            warn(f"skipped, no such file: {entry['source']}")
            continue
        *folders, name = Path(entry["target"]).parts
        folder = os.dup(home)
        for part in folders:
            following = make_entry(folder, part, owner, is_folder=True)
            os.close(folder)
            folder = following
        os.close(make_entry(folder, name, owner, is_folder=stat.S_ISDIR(os.fstat(source).st_mode)))
        os.close(folder)
        mounts.place(source, tree, entry["target"], writable=False)
        os.close(source)
    os.close(home)
    mounts.give(tree, settings["home"], writable=True)


# Window #############################################################################################################################################


def share_window(mounts):
    """Shows the folder with the socket of this container's own compositor, and nothing else of the desktop session."""
    try:
        folder = open_path(mounts.settings["windowFolder"])
    except (OSError, Refused):
        raise Refused("the container has no window; start it from the menu") from None
    try:
        expect(folder, True, "the window's folder")
        if os.fstat(folder).st_uid != mounts.settings["owner"]["uid"]:
            raise Refused("the window's folder is not the owner's")
        mounts.give(mounts.map_owner(folder, writable=False), mounts.settings["windowTarget"], writable=False)
    finally:
        os.close(folder)


# Root ###############################################################################################################################################


def make_root(root, range_start):
    """Makes the container's root folder, empty but for what the NixOS container module would otherwise add as files of host root's."""
    for name in ("usr/bin", "etc", "var/lib/private", "root"):
        (root / name).mkdir(parents=True, exist_ok=True)
    for name in ("etc/os-release", "etc/machine-id"):
        (root / name).touch()
    # systemd-nspawn takes the range that the root folder belongs to, so the maps of the shared folders fit the container.
    for path in (root, *root.rglob("*")):
        os.chown(path, range_start, range_start, follow_symlinks=False)


# Start ##############################################################################################################################################


def listed_projects(settings, name):
    """Reads the folders in a list file of the owner's, one per line, or nothing when there is no such file."""
    path = settings.get(name)
    if not path:
        return []
    try:
        lines = lines_of_owner(path, settings["owner"]["uid"])
    except FileNotFoundError:
        return []
    except (OSError, Refused, UnicodeDecodeError) as error:
        warn(f"skipped, {path}: {error}")
        return []
    return [line.strip() for line in lines if line.strip().startswith("/")]


def projects_to_share(settings):
    """Joins the three lists of folders without duplicates, and without any that would let the container write its own lists."""
    list_names = ("privateProjectsFile", "extraProjectsFile")
    list_files = [settings[name] for name in (*list_names, "privateInstallationsFile") if settings.get(name)]
    listed = [line for name in list_names for line in listed_projects(settings, name)]
    projects = dict.fromkeys(settings["projects"])
    for line in listed:
        # systemd-nspawn takes a colon or a backslash in a path for something else, and no path can hold a NUL.
        if any(character in line for character in ":\\\0"):
            warn(f"skipped, a colon, a backslash or a NUL in its name: {line}")
        else:
            projects[str(Path("/", line.lstrip("/")))] = None
    for project in list(projects):
        if any(Path(list_file).is_relative_to(project) for list_file in list_files):
            warn(f"skipped, it holds a list of the container's folders or tokens: {project}")
            del projects[project]
    return list(projects)


def prepare(settings, work_folder=WORK_FOLDER):
    """Makes every mount and returns the systemd-nspawn arguments."""
    (work_folder / "empty_folder").mkdir(mode=0o555)
    (work_folder / "empty_file").touch(mode=0o444)
    mounts = Mounts(settings, work_folder)
    share_window(mounts)
    share_home(mounts)
    for project in projects_to_share(settings):
        share_project(mounts, project)
    # The container's own configuration sets both.
    mounts.flags += ["--timezone=off", "--resolv-conf=off"]
    for name, path in settings["credentials"].items():
        mounts.flags.append(f"--load-credential={name}:{path}")
    if settings.get("githubTokenDir"):
        mounts.flags.append(f"--bind-ro={settings['githubTokenDir']}:/run/agent-github-tokens")
    return mounts.flags


def main():
    settings = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    make_root(Path(settings["root"]), settings["userRangeStart"])
    try:
        flags = prepare(settings)
    except Refused as error:
        sys.exit(f"Not started: {error}")
    Path(sys.argv[2]).write_bytes(b"".join(os.fsencode(flag) + b"\0" for flag in flags))


if __name__ == "__main__":
    main()
