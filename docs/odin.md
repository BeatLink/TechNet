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
3. Add it to Heimdall's store and root it there under a name of its own, so that
   the installers of other versions stay rooted, then deploy as usual:

```sh
ssh heimdall
P=$(sudo nix-store --add-fixed sha256 /Storage/Services/Attic/build_artifacts/CiscoPacketTracer_920_Ubuntu_64bit.deb)
sudo nix-store --add-root /nix/var/nix/gcroots/packet-tracer-deb-920 --indirect --realise "$P"
```

To raise the version, do these steps with the new `.deb` first, then change
`version` in `desktop-tools.nix`. The new version must be one that the locked
nixpkgs lists in `package.nix`.

`build_artifacts` sits under Attic's `.nobackup` marker, so it is not backed up:
losing it means copying the `.deb` from Odin again. The command is `packettracer9`;
the AppImage forces `xcb`, so it runs under Xwayland on Wayland sessions.

The root is what makes it survive, since nothing in the built system refers to
it. The deb and the package's closure are also in the Attic cache, so a host
that has never had the file substitutes them instead. The cache drops a path no
host has fetched for 30 days, so push them again with `attic push technet
<path>` if that happens or after a version bump.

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
