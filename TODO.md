# To Do

## Turn Mission Center back on

- [ ] Set `missionCenter.enable` back to `true` in `nix/3-profiles/workstation.nix` once `nixos-unstable` has [nixpkgs#607267](https://github.com/NixOS/nixpkgs/pull/607267), which fixes its build with cargo 1.100

## Finish the move from Vigil to X-Monitor

- [ ] Update browser bookmarks from `vigil.heimdall.technet` and `x-monitor.heimdall.technet` to `monitor.heimdall.technet`; links in notifications sent before the switch stop working

Left named Vigil on purpose, because renaming them needs a hand-made change in a running service or an encrypted file:
Trilium's ETAPI token named Vigil; the sops key names (`*_vigil_*`, `vigil_*`) and
`HOMEPAGE_VAR_VIGIL_PASS` inside `homepage_env`; the `.vigil-canary` files, whose archived copies the restore checks compare;
the `vigil-self` monitor id and the Home Assistant automation and webhook ids, which key existing history.

## Finish dropping x- from the app domains

- [ ] Point the X-Tasks desktop and Android apps' sync server at `tasks.heimdall.technet`; `x-tasks.heimdall.technet` no longer resolves

## Confirm the November fixes held

- [ ] Confirm X-Nix's nightly build on Heimdall finishes, now that Odin no longer builds
- [ ] Confirm Tow-Boot no longer starts netconsole after the Rock64's next boot; it was Ragnarok when this was written

On 2026-11-13 Odin's agent peaked at 3.1 GB of its 11.7 GB cap with no OOM, but it logged nothing to show a build ran.

## Move LNXlink's sensors and controls to X-Control

LNXlink was removed from Heimdall and Odin (its repository is deleted). X-Control takes over what it
published to Home Assistant over MQTT.

- [ ] List what Home Assistant used from LNXlink on Heimdall and Odin, and build the equivalents in X-Control
- [ ] Remove the leftover `lnxlink` entities and devices from Home Assistant once X-Control publishes its own
- [ ] Remove the encrypted `lnxlink.yaml` secrets file (by hand, with sops)

## Give BattleTime Companion the computer's location on Odin

- [ ] Check whether Cinnamon runs a GeoClue agent for beatlink; GeoClue never answers `GetClient`
  for a user without one
- [ ] Enable `services.geoclue2` on Odin with an `appConfig` entry for `battletime-companion`, the
  DesktopId the app asks under
- [ ] Turn on "Use where this computer is" in the app's Settings and confirm it finds a place

Until then the app's weather uses a place chosen by name, which already works.

## Move Claude Code's folder out of the home root

- [ ] Point `CLAUDE_CONFIG_DIR` and `CLAUDE_CODE_TMPDIR` at `~/.config/claude` and persist that path instead of `.claude`
  ([`vscodium.nix`](nix/3-laptop/4-apps/programming/vscodium.nix))
- [ ] Move `/Storage/Apps/Programming/VsCodium/home/beatlink/.claude` to `.config/claude` under the same root before deploying
- [ ] Update every path that names `~/.claude`: the global `CLAUDE.md`, its memory links, hooks and scripts in `settings.json`
- [ ] Do the move with no Claude session running, since every open session writes into the old folder

## Replace nix-ld for Antigravity's backend

- [ ] Drop `programs.nix-ld.enable` from [`antigravity.nix`](nix/5-modules/apps/programming/antigravity.nix) once
  [nixpkgs#589441](https://github.com/NixOS/nixpkgs/pull/589441) (or [#586775](https://github.com/NixOS/nixpkgs/pull/586775))
  reaches our `flake.lock`, so the extension runs nixpkgs' `antigravity-cli` instead of downloading its own `agy`
