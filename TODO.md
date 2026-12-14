# To Do

## Finish the move from Vigil to X-Monitor

- [ ] Update browser bookmarks from `vigil.heimdall.technet` and `x-monitor.heimdall.technet` to `monitor.heimdall.technet`; links in notifications sent before the switch stop working

Left named Vigil on purpose, because renaming them needs a hand-made change in a running service or an encrypted file:
Trilium's ETAPI token named Vigil; the sops key names (`*_vigil_*`, `vigil_*`) and
`HOMEPAGE_VAR_VIGIL_PASS` inside `homepage_env`; the `.vigil-canary` files, whose archived copies the restore checks compare;
the `vigil-self` monitor id and the Home Assistant automation and webhook ids, which key existing history.

## Finish dropping x- from the app domains

- [ ] Point the X-Tasks desktop and Android apps' sync server at `tasks.heimdall.technet`; `x-tasks.heimdall.technet` no longer resolves

## Confirm Odin's Ragnarok repository passes its monthly checks

- [ ] Confirm X-Backups' data check of `odin-ragnarok`, started 2026-11-13 09:57 as run #1924, passed
- [ ] Start its extract check through X-Backups once that run ends, and confirm it passes

Both last failed while the Vorta replay held that repository: the extract check on 2026-11-04 exited 2, and the
data check on 2026-11-11 timed out on the lock of its repository. Its weekly check has passed. The target shows
failed until both pass; they next run on their own on 2026-12-04 and 2026-12-11.

## Finish moving the fleet to X-Backups

- [ ] Remove X-Monitor's borg plugin from its TypeScript port (`src/monitors/borg/`) once that port lands; X-Monitor only
  checks X-Backups' health now

## Confirm the November fixes held

- [ ] Confirm X-Nix's nightly build on Heimdall finishes, now that Odin no longer builds
- [ ] Confirm Tow-Boot no longer starts netconsole after Ragnarok's next reboot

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

## Flash the Ragnarok socket with its .technet name

- [ ] Once `socket-ragnarok` is back online, flash it from Heimdall with Device Builder's own ESPHome
  CLI (`esphome run socket-ragnarok.yaml --device socket-ragnarok.technet`, as the `esphome` user)
- [ ] Confirm X-Monitor's "Ragnarok Socket" monitor and the "IoT Sensors" group it belongs to show online

It is the only device not flashed since `.lan` was folded into `.technet`. Home Assistant and X-Monitor
already reach it as `socket-ragnarok.technet` over WireGuard (`10.100.100.18`), so the flash only
updates the name the firmware reports. Until it is online, X-Monitor's "IoT Sensors" group stays failed.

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
