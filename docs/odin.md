# Odin — laptop

| | |
| --- | --- |
| Platform | `x86_64-linux` |
| Modules | [`nix/1-hosts/Odin`](../nix/1-hosts/Odin) |
| Address | `odin.technet`, `10.100.100.2` over WireGuard |

Odin is the workstation, and the machine this repo is normally edited and
deployed from. It is also where several network-wide roles live, so it is worth
treating as infrastructure rather than just a laptop.

## Deploying to Odin

X-Nix switches Odin on its own when `main` moves ([deploying](deploying.md)), and
a bad deploy takes out the session you are working in. Review a risky change with
a `dry-activate` through X-Nix and read the unit list.

`would NOT stop the following changed units: display-manager.service` means the
graphical session survives. If the display manager *would* restart, expect to be
logged out.

A switch that bumps the kernel restarts `nvidia-powerd` against the old loaded
module, so it fails, every later switch exits 4 and X-Nix rolls each one back:
generations climb while `/run/current-system` stays put. Compare `uname -r` with
`readlink /run/current-system/kernel`; rebooting into the newest generation
clears it.

## Desktop environments

[`cinnamon.nix`](../nix/5-modules/desktop/cinnamon/cinnamon.nix) and
[`hyprland.nix`](../nix/5-modules/desktop/hyprland/hyprland.nix)
configure the available sessions. Cinnamon and Hyprland can both be enabled at once —
LightDM lists Wayland sessions alongside X11 ones, so all of them appear at login
and you switch by logging out.

Constraints learned the hard way:

- **Only one display manager.** Cinnamon's module enables LightDM; the Hyprland
  module deliberately declares none. Enabling SDDM too gives two display managers
  fighting for the same VT.
- **Impermanence rejects a file claimed twice.** Both modules wanted
  `.config/mimeapps.list`; only Cinnamon persists it now.
- **LightDM defaults to `minimum-vt = 1`** in nixpkgs, which lands X on the same
  VT as the first getty and breaks Ctrl+Alt+F-key switching. The Cinnamon module
  overrides it to 7 via `extraConfig`, which is emitted after the module's own
  key and therefore wins.

### Hyprland

Configured entirely through home-manager, split across sibling modules under
[`nix/5-modules/desktop/hyprland`](../nix/5-modules/desktop/hyprland) — bar, launcher, notifications, lock screen and
so on are separate programs, since Hyprland is a compositor rather than a
desktop.

- **Start components as systemd user services, not `exec-once`.** `withUWSM =
  true` binds the session to systemd, and home-manager already defines services
  for hyprpaper, hypridle, swaync and waybar. Listing them in `exec-once` as well
  runs two copies: swaync exits with "An instance is already running" and hits
  its restart limit. Only things with no service of their own belong in
  `exec-once`.
- **Config syntax moves between releases.** Check `hyprctl configerrors` after
  any change. As of 0.56: `windowrulev2` → `windowrule` with `match:` prefixes
  and explicit values, `suppressevent` → `suppress_event`, `dwindle:pseudotile`
  removed in favour of the `pseudo` dispatcher, and `togglesplit` is now
  `layoutmsg, togglesplit`.
- **Verify syntax against the running compositor** rather than guessing:
  `hyprctl keyword windowrule "match:class foo, float on"` answers `ok` or names
  the bad field.
- Stale processes survive a rebuild. After changing how a component is launched,
  kill the old one — a rebuild will not do it, and you get two bars.

## Packet Tracer

[`tools/desktop-tools.nix`](../nix/5-modules/apps/tools/desktop-tools.nix)
installs `cisco-packet-tracer_9` from nixpkgs, pinned to 9.2.0 through the
package's `version` argument. Cisco only serves the installer behind a NetAcad
login, so nixpkgs cannot fetch it and the build stops with `Unfortunately, we
cannot download file ...` until that version's `.deb` is in Heimdall's store.
The pin keeps a nixpkgs update from asking for an installer that is not there.

The installer is added once per pinned version:

1. Sign in at <https://www.netacad.com/resources/lab-downloads> and download
   `CiscoPacketTracer_920_Ubuntu_64bit.deb` (the name and hash the package
   expects for each version are in its nixpkgs `package.nix`).
2. Keep it on Odin, in `/Storage/Apps/Tools/PacketTracer/`, and copy it to
   Heimdall, in `/Storage/Services/Attic/build_artifacts/`, beside the cache.
   X-Nix builds Odin's closure on Heimdall, and that build fails when this one
   path cannot be fetched.
3. Start the mirror service on Heimdall, or wait for its daily run, then deploy
   as usual:

```sh
ssh heimdall sudo systemctl start packet-tracer-mirror
```

`packet-tracer-mirror` ([`attic.nix`](../nix/5-modules/services/attic.nix)) takes
every `CiscoPacketTracer_*.deb` in `build_artifacts`, adds it to Heimdall's store,
roots it there under a name of its own per version, pushes it to the Attic cache
and requests it from there.

To raise the version, do these steps with the new `.deb` first, then change
`version` in `desktop-tools.nix`. The new version must be one that the locked
nixpkgs lists in `package.nix`.

`build_artifacts` sits under Attic's `.nobackup` marker, so it is not backed up:
losing it means copying the `.deb` from Odin again. The command is `packettracer9`;
the AppImage forces `xcb`, so it runs under Xwayland on Wayland sessions.

The root is what makes the `.deb` survive in Heimdall's store, since nothing in
the built system refers to it. Another build host substitutes the `.deb` from the
Attic cache. The cache drops a path that goes unused for 30 days, and a push does
not count as a use while the request after it does, so the cache keeps the `.deb`
as long as the service runs and the file stays in `build_artifacts`.

## Tang server

Odin hosts the tang server that unlocks Heimdall, Ragnarok and Thor, configured
in [`tang.nix`](../nix/5-modules/security/tang.nix). It is **gated on an
unlocked desktop session**: `tangd.socket` stops when the screensaver locks.

The consequence is network-wide — a host that reboots while Odin is locked or
away will sit at its passphrase prompt rather than unlocking. That is
deliberate, but it makes Odin a dependency of every other host's boot.

Addresses served are set by `technet.security.tang.addresses`, defaulting to the
WireGuard address then the LAN one. Thor overrides this to its USB link address.

## nixtool

The module is imported for every host by `mkHost` and configured by
[`nixtool.nix`](../nix/5-modules/apps/system/nixtool.nix), but only Odin
enables it, in its [host module](../nix/1-hosts/Odin/default.nix), which
renders `/etc/nixtool/nixtool-config.json`. Installer credentials are named as
sops paths rather than values, so nothing sensitive reaches the Nix store.

nixtool installs hosts but no longer deploys them; that is X-Nix's job
([deploying](deploying.md)).

### Install credentials

Odin installs every host, so it holds every host's `ENCRYPTION_KEY`,
`SSH_HOST_KEY` and `SSH_INITRD_KEY`. The host keys matter as much as the
passphrase: `sops.age.sshKeyPaths` derives each host's age identity from
`ssh_host_ed25519_key`, so a reinstall that generates a fresh one leaves the
machine unable to decrypt its own secrets.

nixtool decrypts every credential itself with your own age key, so no host key
can read them. Every host's disk passphrase lives as `<host>_encryption_key` in
[`nixtool.yaml`](../secrets/admin/nixtool.yaml), beside every host's SSH host
and initrd keys. No host holds a copy of its own: `rebind-clevis-fleet <host>` on Odin
pipes it over SSH into the host's `rebind-clevis` when its bindings need
renewing.

`SSH_PASSWORD` is not stored. It is whatever the target's live installer was
given that boot, so `install-nixos` prompts for it.

## KeePassXC

One copy runs, as `keepassxc.service`
([`keepassxc.nix`](../nix/5-modules/apps/core/keepassxc.nix)). The menu entry,
opening a database file and the `keepassxc` command share one launcher from
[`session-apps.nix`](../nix/5-modules/desktop/session-apps.nix). It starts the
service if it is down, waits up to 10 seconds for `/tmp/keepassxc-beatlink.socket`
and raises the window by connecting to it. If nothing answers, it shows a message
and stops.

A second copy cannot get the bus name `org.freedesktop.secrets`, and KeePassXC then
turns its secret service off in the `keepassxc.ini` that both copies share. Its own
check for a running copy does not prevent this: it starts a full copy when the lock
is held and the socket does not answer, or when `SingleInstance` is off in the
settings it reads.

- The service sets `Enabled=true` under `[FdoSecrets]` and `SingleInstance=true`
  under `[General]` before each start, so turning either off in the settings lasts
  until the next start.
- The launcher hands files over with a read-only settings file of its own
  (`KPXC_CONFIG`), so turning `SingleInstance` off while KeePassXC runs does not
  start a second copy either.
- The service and the launcher both set `TMPDIR=/tmp`, so the command finds the
  running copy from a shell with another `TMPDIR`.
- The age cleanup of `/tmp` skips the lock and the socket.
- `--config` and `--localconfig` are refused.
- `--lock` never starts the service.
- `--keyfile`, `--pw-stdin` and `--minimized` have no effect on a running copy.

## SSH keys

Odin has no private key on disk. [`keepassxc.nix`](../nix/5-modules/apps/core/keepassxc.nix)
has KeePassXC add the keys in its database to gcr-ssh-agent at
`/run/user/1000/gcr/ssh`, and it takes them out again when the database locks,
which it does with the desktop session. So `Permission denied (publickey)` from
every host at once means an empty agent, not a fault on the hosts: check
`ssh-add -l`, and expect any SSH-driven job to fail once the screen locks.

## Cross-architecture builds

`boot.binfmt.emulatedSystems` includes `aarch64-linux`, and `nix.settings.extra-platforms`
lists it too, so Odin can build aarch64 packages. This is qemu emulation and
therefore slow, and building Thor's whole closure this way has frozen Odin: hosts
are built on Heimdall ([deploying](deploying.md#driving-x-nix-from-a-session)).

Note the limits of emulation: it works for *building*, but not for running
foreign-architecture tools that talk to the host kernel. See the disko
architecture note in [thor.md](thor.md#3-run-the-install).

## Claude Code

[`app-slices.nix`](../nix/5-modules/desktop/app-slices.nix) places desktop apps
in user slices through prefix drop-ins on the transient `app-<id>-<pid>.scope`
units GLib creates. An app started outside GLib, such as one restored by the
session, stays in `session-N.scope`. The VS Code extension's
`claudeProcessWrapper` gives each Claude session its own scope in
`agents.slice`, capped by [`memory-guard.nix`](../nix/5-modules/system/memory-guard.nix).

## Agent containers

Claude Code and Antigravity each have a NixOS container
([`agent-containers`](../nix/5-modules/apps/programming/agent-containers)),
`claude` and `antigravity`, shown in a window of its own. Each reaches the
internet, its own home and the listed project folders, and nothing else of Odin.
The two run beside the programs installed on Odin itself.

### Daily use

Everything is in the desktop's menu, under Development:

| Menu entry | What it does |
| --- | --- |
| Claude Code (container), Antigravity (container) | Opens the window and starts the container |
| ...: stop the container | Stops both |
| ...: send my clipboard in | Puts the desktop's copied text on the container's clipboard |
| ...: take its clipboard out | Puts the container's copied text on the desktop's clipboard |

The same is `agent-container start|stop|paste-in|copy-out claude|antigravity` in
a terminal, which can be bound to a key. Closing the window or the application
stops the container too. If a window closes at once, read
`journalctl -u container@claude`.

A container keeps only its home, in `/Storage/Apps/Programming/ClaudeContainer`
and `/Storage/Apps/Programming/AntigravityContainer`. Everything else in it is
made anew at each start. A switch leaves a running container as it is; the new
configuration applies at its next start.

### Signing in

There is no browser inside. A link that a program opens is put on the
container's clipboard, with a message saying so.

1. Start the sign-in in the container's window.
2. Choose "take its clipboard out" and paste the link into the desktop's browser.
3. If the page shows a code, copy it, choose "send my clipboard in" and paste it
   in the container.
4. If the browser ends on a `http://localhost:...` address that does not load,
   the program is waiting for that address inside the container. Copy the address
   from the browser, send it in, and run `curl '<address>'` in the editor's
   terminal in the container.

### Folders

`projects.json` in the module's folder lists the folders both containers may
write to; add one there, or set
`technet.apps.programming.agentContainers.<name>.projects` for one container. A
folder keeps its path and the files their owner. One that does not exist is
skipped, and so is one with a link in the place of `.git` or its settings; the
journal of `container@<name>` says which.

- `.git/config` and `.git/hooks` are read-only, so `git remote add`, `git config`
  and `git push -u` fail inside. Run them on Odin.
- Files and folders named `.env`, `password.hash` or `dev-data` show up empty
  (`hiddenNames`). They are looked for when the container starts, so one made
  later is visible until the next start.
- Claude's rule files (`CLAUDE.md`, `settings.json`, `agents`, `scripts`, `packs`,
  `sections`, `skills`, `commands`) are read-only in `~/.claude`. After a change
  to `CLAUDE.md` or `settings.json` on Odin, start the container again: a program
  that saves by replacing the file leaves the container with the old one.

This repository is public, so a folder whose name should not be published goes in
the container's private list instead, a file on Odin outside this repository:
`/Storage/Files/13-Tech/TechNet/agent-containers/<name>.folders`
(`privateProjectsFile`). It holds one absolute path per line and is read when the
container starts, so a change applies at the next start, without a switch. Lines
that do not start with `/` are ignored, and the file may be missing. It must be an
ordinary file of the owner's, or it is skipped.

```bash
mkdir -p /Storage/Files/13-Tech/TechNet/agent-containers
echo "/Storage/Files/Example" >> /Storage/Files/13-Tech/TechNet/agent-containers/agents.folders
```

- A name with a colon or a backslash is skipped, since systemd-nspawn misreads it.
- A folder that holds this list, the list of temporary shares or the private list of
  [GitHub accounts](#github-and-signing) is never shared, since an agent could then
  give itself more folders or tokens.
- List only folders of your own files, never a system folder or `~/.claude` with
  the rule files. Nothing refuses them: an agent could write to them, or the
  container could fail to start.
- Only the listed folder's own `.git/config` and `.git/hooks` are closed. Those of
  a repository deeper inside it stay writable.

### GitHub and signing

The `agents` container gets GitHub tokens from a GitHub App
(`technet.apps.programming.agentContainers.agents.githubApp`). On Odin,
`agent-github-tokens-agents.service` runs
[`mint_github_tokens.py`](../nix/5-modules/apps/programming/agent-containers/mint_github_tokens.py)
every 30 minutes and before the container starts. It makes one token per listed
account, each valid for an hour, as
`/run/agent-github-tokens/<account in lower case>` in the container. `git` and `gh`
use the one of the repository's owner. The app's key stays on Odin.

`githubApp.installations` lists the accounts. One whose name or installation
number should not be published goes in the container's private list instead, a file
on Odin outside this repository:
`/Storage/Files/13-Tech/TechNet/agent-containers/<name>.installations`
(`privateInstallationsFile`). To add one:

1. Install the GitHub App on the organisation, for the repositories the agents may
   use.
2. In the organisation's settings on GitHub, open GitHub Apps and choose Configure
   beside the app. The number at the end of the page's address is the installation
   number: `https://github.com/organizations/example-org/settings/installations/12345678`.
3. Add a line with the name and the number, and renew the tokens:

```bash
mkdir -p /Storage/Files/13-Tech/TechNet/agent-containers
echo "example-org 12345678" >> /Storage/Files/13-Tech/TechNet/agent-containers/agents.installations
sudo systemctl start agent-github-tokens-agents
```

The token is there at once, in a running container too, without a switch. To
remove an account, delete its line and start the service again, which deletes its
token file. A token that an agent has already read works until its hour is over;
uninstall the app from the organisation to end its access as well.

- Empty lines and lines that start with `#` are ignored, and the file may be
  missing. It must be an ordinary file of the owner's, or it is skipped.
- A line that is malformed, or names an account that is already listed, is skipped,
  and one that GitHub refuses gets no token. The other tokens are renewed all the
  same. The service then ends as failed, and `journalctl -u agent-github-tokens-agents`
  gives the line's number, not its text.
- A token that could not be renewed stays until 55 minutes after it was made, five
  before GitHub ends it.

A container without `githubApp` has no token: public repositories can be fetched,
and nothing can be pushed. `githubTokenFile` gives it one from a path under
`/run/secrets`. Commits are unsigned unless `signingKeyFile` names a key there.
Make both for the container alone, and never point them at the key or token that
Odin uses.

### What the containers do not protect against

- **Project folders.** An agent can write anything into them, and Odin later runs
  or follows what is there: a `Makefile`, `package.json` scripts, a flake,
  `.vscode` tasks, `.envrc`, `.claude` hooks. Read the changes before running
  anything in a project on Odin.
- **git on Odin.** Closing `.git/config` and `.git/hooks` stops the direct way. An
  agent can still make another repository inside a project, or a
  `.git/commondir` file that sends git to other settings, and git runs commands
  from those. VSCodium on Odin runs git in every folder it has open. A new
  worktree or submodule is the same risk.
- **What is readable.** The whole Nix store and every file in the project folders,
  the encrypted `secrets/` of this repository included. The internet is open, so
  whatever can be read can be sent away.
- **The clipboard you carry over.** Text taken out was chosen by the container. Do
  not paste it into a terminal unread.
- **The window.** The compositor is a program on Odin that listens to the
  container. A flaw in it, or in the kernel's user namespaces, is a way out.
- **Addresses on the internet.** Services that the home connection publishes are
  reached like any other public address.

### How it is closed

- **Users.** Container root is an unused user number on Odin (`userRangeStart`).
  In the shared folders only the owner's account is mapped, by mounts that
  [`prepare_container.py`](../nix/5-modules/apps/programming/agent-containers/prepare_container.py)
  makes. It opens every path without following a link, since an agent can plant one
  that leads to a file of Odin's. systemd-nspawn's own `owneridmap` cannot replace them: it uses the user
  number for the group as well, so files would get group 1000 and not 999. Its
  `idmap` would let container root write files as root.
- **Nix.** The container module shares the Nix daemon's socket and writable
  profile and garbage collector folders. The unit covers `/nix/var/nix` with an
  empty folder of its own, so there are no builds inside, and a setuid file made
  there never reaches Odin.
- **Compositor.** labwc runs as the user, built without Xwayland, with no programs
  on its path. Its key, mouse and menu lists must stay non-empty: labwc fills an
  empty one with defaults that run a terminal on Odin.
- **Network.** The `agent-containers-*` chains drop everything a container sends to
  Odin, to private addresses and over IPv6. `agent-containers-firewall.service`
  sets them, apart from Odin's own firewall, and takes them away when it stops,
  unless a container is running. A container does not start without them. Containers need Odin to forward
  packets, so the same chain drops every new connection that would pass through
  Odin from elsewhere; libvirt's `virbr*` networks are left to libvirt.
- **Menu.** A polkit rule lets the user start and stop these two units and nothing
  else.

### Checking a container

With the container running:

```bash
sudo python3 -I nix/5-modules/apps/programming/agent-containers/check_container.py claude
```

It tries what should be open and what should be closed, and ends with the number
of failures. It prints no contents.

### Taking the agents off Odin

`technet.apps.programming.agentContainers.<name>.removeFromHost`, off by default,
removes the same agent from Odin itself: Claude Code from VSCodium and the path,
or Antigravity. Set it once the container is signed in and known to work. Odin's
`~/.claude` stays where it is, since the container reads the rule files from it.
Trilium's Claude Agent chat uses the `claude` command, so it stops working.

## MCP servers

Claude Code and Antigravity get no MCP servers. The `mcp-removal` unit
([`mcp-removal.nix`](../nix/5-modules/apps/programming/mcp-removal/mcp-removal.nix))
empties every `mcpServers` list, the user's and each project's, in
`~/.claude/.claude.json` and `~/.gemini/config/mcp_config.json` at boot and
whenever the unit changes. An app that is open keeps its connections until it is
restarted. If a list comes back, run `sudo systemctl restart mcp-removal`.
Antigravity still loads servers that its own plugins bring, such as the
conversation pane's.

Claude Code's managed settings ([`vscodium.nix`](../nix/5-modules/apps/programming/vscodium.nix))
also allow no server from any other source: `claude mcp add`, a project's
`.mcp.json`, a plugin or a claude.ai connector. Servers an app registers inside
its own session are not covered, so the VSCodium extension's and Trilium's
Claude Agent chat keep theirs. The conversation pane is a plugin whose tool is
named like an MCP tool: its name, `vscode-llm-manager`, is on the allowed list,
and a deny rule for `mcp__*` would block it.

Do not block servers with `/etc/claude-code/managed-mcp.json` instead: with that
file Claude Code refuses `--strict-mcp-config` and `--mcp-config`, which every
Agent SDK app (Trilium's Claude Agent chat) passes.

CODEX has its own servers, declared in [`codex.nix`](../nix/5-modules/apps/core/codex.nix).
Their tokens are in `secrets/3-laptop/claude-mcp.yaml`, `codex.yaml`,
`trilium.yaml` and `x-fitness.yaml`.

## Troubleshooting

- **IO pressure.** Rank `/sys/fs/cgroup/**/io.pressure` first, then
  `/proc/<pid>/io`. Syncthing's own index database was the culprit once; its
  `counts` table gives live and deleted totals at once, where scanning `files`
  takes minutes.
- **Wireless keyboard lag** is 2.4 GHz contention: the MT7921's Wi-Fi shares an
  antenna with its Bluetooth. Check the band with
  `nmcli -f ACTIVE,SSID,CHAN,FREQ device wifi list`; a switch does not
  re-associate until the connection goes down and up.
- **A WebKitGTK app dies with SIGFPE** and only a coredump, in
  `WebKit::DisplayLink::platformInitialize`: a connected but unlit output (the
  closed lid's `eDP-1`) reports a refresh rate of 0. The fix is in
  [`linux-sidebar.nix`](../nix/5-modules/apps/tools/linux-sidebar.nix).
- **An app moved off Flatpak** that cannot find its files may carry
  `~/.var/app/…` paths in its own database or config, as itch did in
  `~/.config/itch/db/butler.db`. Grep for `.var/app` before changing persistence.
- **Cinnamon.** `gdbus call --session --dest org.Cinnamon --object-path /org/Cinnamon --method org.Cinnamon.Eval '<js>'`
  runs JavaScript in the live session. Re-enabling an applet reuses its cached
  module, so new `applet.js` code needs
  `imports.ui.extension.reloadExtension('<uuid>', imports.ui.extension.Type.APPLET)`.
  Muffin reads `cinnamon-monitors.xml` only at session start, numbers monitors
  in block order, and puts panels on the first block but hot corners on the
  `<primary>` output, so the two must name the same output.
