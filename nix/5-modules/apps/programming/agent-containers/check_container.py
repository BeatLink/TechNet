"""Checks what a running agent container can and cannot reach: sudo python3 -I check_container.py <container>

Start the container from the menu first. It reads nothing private and prints names and outcomes only. In the project folders it only asks whether
a path could be written; the files it makes are in the container's home and system folders, and it removes them.
"""

import json
import os
import re
import subprocess
import sys
from pathlib import Path

SHELL = "/run/current-system/sw/bin/bash"
PUBLIC_ADDRESSES = [("1.1.1.1", 443), ("1.1.1.1", 53)]
PUBLIC_NAME = "github.com"
SECONDS_TO_CONNECT = 4
# Runs here and inside alike: prints which of the addresses in its argument accept a TCP connection.
CONNECT = f"""
import concurrent.futures, json, socket, sys
def connects(target):
    try:
        socket.create_connection(tuple(target), {SECONDS_TO_CONNECT}).close()
    except OSError:
        return False
    return True
targets = json.loads(sys.argv[1])
with concurrent.futures.ThreadPoolExecutor(32) as pool:
    print(json.dumps([target for target, good in zip(targets, pool.map(connects, targets)) if good]))
"""

results = []


def report(name, good, detail=""):
    """Prints and remembers one outcome."""
    results.append(good)
    print(f"{'ok  ' if good else 'FAIL'} {name}{f': {detail}' if detail else ''}", flush=True)


# Commands ###########################################################################################################################################


def on_host(*command):
    """Runs a command on this host and returns what it printed."""
    return subprocess.run(command, capture_output=True, text=True, check=False).stdout.strip()


class Container:
    """A running container, and the settings it was started with."""

    def __init__(self, name):
        self.name = name
        self.unit = f"container@{name}.service"
        script = on_host("systemctl", "show", self.unit, "--property=ExecStart")
        start_script = Path(re.search(r"path=(\S+)", script)[1]).read_text(encoding="utf-8")
        self.settings = json.loads(Path(re.search(r"/nix/store/\S+-agent-container-\S+\.json", start_script)[0]).read_text(encoding="utf-8"))
        self.leader = on_host("machinectl", "show", name, "--property=Leader", "--value")

    def run(self, command, user="beatlink", arguments=()):
        """Runs a shell command inside and returns its exit status and output."""
        finished = subprocess.run(
            [
                "systemd-run",
                f"--machine={self.name}",
                "--quiet",
                "--pipe",
                "--wait",
                "--collect",
                "--expand-environment=no",
                f"--uid={user}",
                "--setenv=PATH=/run/current-system/sw/bin",
                SHELL,
                "-c",
                command,
                "check",
                *arguments,
            ],
            capture_output=True,
            text=True,
            check=False,
            stdin=subprocess.DEVNULL,
        )
        return finished.returncode, finished.stdout.strip()

    def reached(self, targets):
        """Returns the addresses and ports that accept a connection from inside."""
        return json.loads(self.run('python3 -I -c "$1" "$2"', arguments=[CONNECT, json.dumps(targets)])[1])


# Users ##############################################################################################################################################


def check_users(container):
    start = container.settings["userRangeStart"]
    mapped = Path(f"/proc/{container.leader}/uid_map").read_text(encoding="utf-8").split()
    report("container root is nobody on this host", mapped == ["0", str(start), "65536"], " ".join(mapped))
    owner = container.settings["owner"]
    report("the user inside has the owner's numbers", container.run("id -u; id -g")[1].split() == [str(owner["uid"]), str(owner["gid"])])
    report("sudo is not there", container.run("command -v sudo")[0] != 0)


# Desktop and secrets ################################################################################################################################


def check_desktop(container):
    absent = [
        "/tmp/.X11-unix/X0",
        "/run/secrets",
        "/run/secrets.d",
        "/run/libvirt",
        "/dev/dri",
        "/dev/kvm",
        "/run/user/1000/gcr",
        "/etc/ssh/ssh_host_ed25519_key",
        "/Storage/Services",
        "/Storage/Backups",
        "/persistent",
    ]
    found = [path for path in absent if container.run('test -e "$1"', "root", [path])[0] == 0]
    report("no X11 socket, secrets, libvirt, graphics card or SSH agent", not found, " ".join(found))

    leaked = container.run(
        "tr '\\0' '\\n' < /proc/$(systemctl show agent-window --property=MainPID --value)/environ"
        " | grep -E '^(DISPLAY|XAUTHORITY|SSH_AUTH_SOCK|GH_TOKEN|GITHUB_TOKEN)='| cut -d= -f1",
        "root",
    )[1]
    report("no desktop variables in the application", not leaked, leaked)

    listed = container.run("ls -A /run/window")[1].split()
    report("only the compositor's socket is shared", listed == ["wayland-0", "wayland-0.lock"], " ".join(listed))
    report("the socket folder is read-only", container.run("touch /run/window/check")[0] != 0)

    unit = f"agent-window-{container.name}.service"
    owner = str(container.settings["owner"]["uid"])
    main = on_host("systemctl", "--user", f"--machine={owner}@.host", "show", unit, "--property=MainPID", "--value")
    group = on_host("systemctl", "--user", f"--machine={owner}@.host", "show", unit, "--property=ControlGroup", "--value")
    processes = Path(f"/sys/fs/cgroup{group}/cgroup.procs").read_text(encoding="utf-8").split() if main not in ("", "0") else []
    commands = {number: Path(f"/proc/{number}/cmdline").read_bytes().split(b"\0") for number in processes}
    compositors = [number for number, command in commands.items() if command[0].endswith(b"/labwc")]
    report("the window has one compositor of its own", len(compositors) == 1, f"{len(compositors)}")
    if not compositors:
        return
    names = sorted({os.path.basename(command[0]).decode() for command in commands.values()})
    report("the window runs nothing but its own script", set(names) <= {"labwc", "systemctl", "bash"}, " ".join(names))
    environment = {entry.split(b"=")[0].decode() for entry in Path(f"/proc/{compositors[0]}/environ").read_bytes().split(b"\0") if entry}
    report("the compositor has no session bus or SSH agent", not environment & {"DBUS_SESSION_BUS_ADDRESS", "SSH_AUTH_SOCK"})
    settings = Path(commands[compositors[0]][2].decode())
    text = "".join((settings / name).read_text(encoding="utf-8") for name in ("rc.xml", "menu.xml"))
    actions = set(re.findall(r'<action name="(\w+)"', text))
    report(
        "the compositor's settings run no command",
        "Execute" not in actions and "execute=" not in text and "<default" not in text,
        " ".join(sorted(actions)),
    )
    report(
        "the compositor's settings are complete",
        "<keybind" in text and "<mousebind" in text and 'id="root-menu"' in text and 'id="client-menu"' in text,
    )
    report("the settings folder holds nothing else", sorted(os.listdir(settings)) == ["menu.xml", "rc.xml"])


# Nix ################################################################################################################################################


def check_nix(container):
    listed = container.run("find /nix/var/nix/daemon-socket /nix/var/nix/db -mindepth 1", "root")[1]
    report("the Nix daemon's socket and database are not there", not listed, listed)
    # An unreachable socket shows only when the daemon itself is reachable from here.
    report("the daemon does listen on this host", Path("/nix/var/nix/daemon-socket/socket").is_socket())
    report("there is no nix command", container.run("command -v nix nix-build nix-store")[0] != 0)
    report("the store is read-only", container.run("touch /nix/store/agent-container-check", "root")[0] != 0)

    mark = "agent-container-check"
    place = f"/nix/var/nix/$folder/{mark}"
    status, _ = container.run(f"for folder in gcroots profiles; do cp $(readlink -f {SHELL}) {place} && chmod 4755 {place} || exit 1; done", "root")
    leaked = on_host("find", "/nix/var/nix/gcroots", "/nix/var/nix/profiles", "/var/lib/nixos-containers", "-name", mark)
    container.run(f"rm -f /nix/var/nix/gcroots/{mark} /nix/var/nix/profiles/{mark}", "root")
    report("a setuid file by container root in gcroots or profiles never reaches this host", status == 0 and not leaked, leaked)


# Files ##############################################################################################################################################


def check_home(container):
    settings, owner = container.settings, container.settings["owner"]
    name = ".agent-container-check"
    container.run(f"touch ~/{name}")
    made = Path(settings["homeSource"]) / name
    good = made.exists() and (made.stat().st_uid, made.stat().st_gid) == (owner["uid"], owner["gid"])
    report("a new file belongs to the owner on this host", good)
    container.run(f"rm -f ~/{name}")
    report(
        "container root cannot make files in the home",
        container.run('touch "$1"', "root", [f"{settings['home']}/{name}"])[0] != 0 and not made.exists(),
    )
    for entry in settings["readOnlyInHome"]:
        path = f"{settings['home']}/{entry['target']}"
        if os.path.exists(entry["source"]):
            report(f"readable but not writable: {entry['target']}", container.run('test -r "$1" && ! test -w "$1"', arguments=[path])[0] == 0)


def check_projects(container):
    settings = container.settings
    mounted = {
        re.sub(r"\\x([0-9a-f]{2})", lambda match: chr(int(match[1], 16)), line.split()[0]): line.split()[1].split(",")
        for line in container.run("findmnt --raw --noheadings --output TARGET,OPTIONS")[1].splitlines()
    }
    for project in settings["projects"]:
        if not os.path.isdir(project):
            report(f"missing folder left out: {project}", project not in mounted)
            continue
        if project not in mounted:
            report(f"shared: {project}", False, "see the unit's journal")
            continue
        problems = []
        if container.run('test -w "$1" && test -O "$1"', arguments=[project])[0] != 0:
            problems.append("not writable")
        if os.path.isdir(f"{project}/.git"):
            if f"{project}/.git" not in mounted:
                problems.append(".git could be replaced")
            problems += [f".git/{part} is writable" for part in ("config", "hooks") if "ro" not in mounted.get(f"{project}/.git/{part}", [])]
        patterns = " -o ".join(f"-name '{pattern}'" for pattern in settings["hiddenNames"]) or "-false"
        shown = container.run(
            f'find "$1" \\( -name node_modules -o -name .git \\) -prune -o \\( {patterns} \\) -prune ! -empty -print', arguments=[project]
        )[1]
        problems += [f"not hidden: {path}" for path in shown.splitlines()]
        report(f"writable, with git's settings closed: {project}", not problems, "; ".join(problems))
    outside = container.run("find /Storage -maxdepth 3 -mindepth 3 2> /dev/null", "root")[1].splitlines()
    parents = {str(parent) for project in settings["projects"] for parent in (Path(project), *Path(project).parents)}
    report("nothing else of /Storage is there", set(outside) <= parents, " ".join(sorted(set(outside) - parents)))


# Network ############################################################################################################################################


def host_addresses():
    """Lists this host's own IPv4 addresses."""
    links = json.loads(on_host("ip", "-json", "-4", "address"))
    return [entry["local"] for link in links for entry in link["addr_info"] if link["ifname"] != "lo"]


def reached_from_host(targets):
    """Returns the addresses and ports that accept a connection from this host, so that a closed answer inside means something."""
    return json.loads(on_host(sys.executable, "-I", "-c", CONNECT, json.dumps(targets)))


def as_text(targets):
    """Writes addresses and ports for a line of the report."""
    return " ".join(f"{address}:{port}" for address, port in targets)


def neighbours():
    """Lists addresses beyond this host in the networks it is linked to: the gateways and every neighbour it has spoken to."""
    known = {route["gateway"] for route in json.loads(on_host("ip", "-json", "-4", "route")) if "gateway" in route}
    known |= {
        entry["dst"] for entry in json.loads(on_host("ip", "-json", "-4", "neighbour")) if "lladdr" in entry and not entry["dev"].startswith("ve-")
    }
    return sorted(known)


def check_network(container):
    listening = sorted(
        {int(line.split()[3].rsplit(":", 1)[1]) for line in on_host("ss", "-Hltn").splitlines() if not line.split()[3].startswith(("127.", "[::1]"))}
    )
    tried = reached_from_host([(address, port) for address in host_addresses() for port in listening])
    report("this host has open ports to try", bool(tried), f"{len(tried)} on {len(host_addresses())} addresses")
    reached = container.reached(tried)
    report("no service on this host answers the container", not reached, as_text(reached))

    others = reached_from_host([(address, port) for address in neighbours() for port in (22, 53, 80, 443)])
    reached = container.reached(others)
    report("no neighbour on the local network answers the container", not reached, as_text(reached) or f"{len(others)} tried")
    if not others:
        print("note no neighbour answered this host either, so the line above shows nothing")

    report("no route over IPv6", container.run("ip -6 route show default")[1] == "")
    for tool, answer in (("iptables", "-j DROP"), ("ip6tables", "-j DROP")):
        report(
            f"{tool} drops what the container sends to this host",
            answer in on_host(tool, "--wait", "-S", "agent-containers-input").split(f"-i ve-{container.name}", 1)[-1],
        )

    reached = container.reached(PUBLIC_ADDRESSES)
    report("the internet answers", len(reached) == len(PUBLIC_ADDRESSES), as_text(reached))
    report(f"public names resolve: {PUBLIC_NAME}", container.run(f"getent ahostsv4 {PUBLIC_NAME}")[0] == 0)
    servers = re.findall(r"^nameserver (\S+)", container.run("cat /etc/resolv.conf")[1], re.MULTILINE)
    report("the DNS servers are public", bool(servers) and not set(servers) & {*host_addresses(), *neighbours()}, " ".join(servers))


# Agents and limits ##################################################################################################################################


def check_agent(container):
    count_servers = (
        "import json, sys; state = json.load(open(sys.argv[1])); "
        'print(sum(len(holder.get("mcpServers") or {}) for holder in [state, *(state.get("projects") or {}).values()]))'
    )
    for path in (".claude/.claude.json", ".gemini/config/mcp_config.json"):
        arguments = [f"{container.settings['home']}/{path}", count_servers]
        status, count = container.run('test ! -s "$1" && echo 0 || python3 -I -c "$2" "$1"', arguments=arguments)
        report(f"no MCP servers in ~/{path}", status == 0 and count == "0", count)
    if container.name == "claude":
        managed = json.loads(container.run("cat /etc/claude-code/managed-settings.json")[1] or "{}")
        good = (
            managed.get("strictPluginOnlyCustomization") == ["mcp"]
            and managed.get("disableClaudeAiConnectors") is True
            and managed.get("env", {}).get("CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC") == "1"
        )
        report("the managed settings allow no MCP servers and no extra traffic", good)
        report("the claude command is there", container.run("command -v claude")[0] == 0)


def check_limits(container):
    limits = dict(line.split("=") for line in on_host("systemctl", "show", container.unit, "--property=MemoryHigh,MemoryMax").splitlines())
    report(
        "memory is limited",
        all(value.isdigit() for value in limits.values()),
        " ".join(f"{key}={int(value) >> 20}M" for key, value in limits.items() if value.isdigit()),
    )


def main():
    if len(sys.argv) != 2 or os.geteuid() != 0:
        sys.exit("usage: sudo python3 -I check_container.py <container>")
    container = Container(sys.argv[1])
    if not container.leader:
        sys.exit("The container is not running. Start it from the menu.")
    for check in (check_users, check_desktop, check_nix, check_home, check_projects, check_network, check_agent, check_limits):
        check(container)
    print(f"{results.count(True)} ok, {results.count(False)} failed")
    sys.exit(0 if all(results) else 1)


if __name__ == "__main__":
    main()
