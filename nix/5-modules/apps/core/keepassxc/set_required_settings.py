"""Turns on KeePassXC's secret service and single instance, leaving every other byte as it is: set_required_settings.py <keepassxc.ini>

Prints outcomes, never a line of the file, since it may hold keys. Run it only while KeePassXC is down.
"""

import os
import re
import sys
import tempfile
from pathlib import Path

REQUIRED_SETTINGS = [(b"[General]", b"SingleInstance"), (b"[FdoSecrets]", b"Enabled")]


# Settings ###########################################################################################################################################


def turn_on(content, section, name):
    """Returns the settings with the named one of the section on."""
    setting = name + b"=true"
    setting_line = re.compile(rb"\s*%s\s*=(.*)" % re.escape(name), re.DOTALL)
    lines = content.splitlines(keepends=True)
    line_ending = b"\r\n" if lines and lines[0].endswith(b"\r\n") else b"\n"
    result = []
    after_header = None
    in_section = is_set = False
    for line in lines:
        if line.lstrip().startswith(b"["):
            in_section = line.strip() == section
            if in_section:
                after_header = len(result) + 1
        elif in_section and (match := setting_line.fullmatch(line)):
            is_set = True
            if match[1].strip() != b"true":
                line = setting + line[len(line.rstrip(b"\r\n")) :]
        result.append(line)
    if is_set:
        return b"".join(result)
    addition = [setting + line_ending]
    if after_header is None:
        after_header = len(result)
        addition.insert(0, section + line_ending)
    if after_header and not result[after_header - 1].endswith(b"\n"):
        addition.insert(0, line_ending)
    result[after_header:after_header] = addition
    return b"".join(result)


# File ###############################################################################################################################################


def replace(path, content, mode):
    """Puts the content in place of the file in one step."""
    descriptor, copy = tempfile.mkstemp(dir=path.parent, prefix=f"{path.name}.")
    try:
        with os.fdopen(descriptor, "wb") as file:
            file.write(content)
            os.fchmod(file.fileno(), mode)
            file.flush()
            os.fsync(file.fileno())
        os.replace(copy, path)
    except BaseException:
        os.unlink(copy)
        raise


def main():
    path = Path(sys.argv[1]).resolve()
    try:
        try:
            content, mode = path.read_bytes(), path.stat().st_mode & 0o777
        except FileNotFoundError:
            path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
            content, mode = b"", 0o600
        changed = content
        for section, name in REQUIRED_SETTINGS:
            changed = turn_on(changed, section, name)
        if changed == content:
            print("The secret service and the single instance are already on.")
            return
        replace(path, changed, mode)
    except OSError as error:
        sys.exit(f"The settings are left as they are: {error.strerror}")
    print("The secret service or the single instance was off or not set, and both are on.")


if __name__ == "__main__":
    main()
