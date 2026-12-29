# Upstream audit — local packages, overlays and workarounds

| | |
| --- | --- |
| Date | 2026-12-12 |
| nixpkgs | `aa994752b2` (the `flake.lock` pin on `origin/main` at `564a854f`) |
| Method | Each site read in the tree and compared with the pinned nixpkgs source; Jackett and Comet checked on GitHub |

Every package this flake builds itself, every overlay, `override` and `overrideAttrs`, and every other stopgap in the
tree, checked for whether nixpkgs or the upstream project has caught up. Nothing here was built or deployed to test it:
"removable" means the reason given in the tree no longer holds in the pinned source, not that a host has run without it.

## Removed

Dropped in the same change as this file.

The Cinnamon hot-corner barrier patch was dropped as well: linuxmint/cinnamon `acd8a700` fixes it in 6.8.5, and nixpkgs (6.8.4) will pick that up on its own. Until it does, hot corners can again leak barriers on monitor changes.

| Site | What it does | Why it can go |
| --- | --- | --- |
| [`nvidia.nix`](../nix/4-platforms/gpu/nvidia.nix) — the `for program in nvidia-cuda-mps-control …` loop | Reinstalls the NVIDIA tools with two separate `patchelf` calls (nixpkgs#576397) | nixpkgs' `nvidia-x11/builder.sh` now makes the two calls itself, citing nixpkgs#576412. Keep the `nvidia_drv.so` line below it (see next section). |
| [`esphome.nix`](../nix/5-modules/services/esphome.nix) — the `esphome` override and `esphome-device-builder` override | Strips the extra quotes from `'python'` and `''` in `makeWrapperArgs` | nixpkgs' ESPHome 2026.11.2 now passes `"python"` and `""` unquoted, so the map matches nothing and is a no-op. `esphome-device-builder` only existed to take the patched `esphome`. TechNet's own `ExecStart` went too: the nixpkgs module now runs `esphome-device-builder` itself. Its remote build server is bound to 127.0.0.1:6055. |
| [`jackett.nix`](../nix/5-modules/services/jackett.nix) — `definitionOverrides` for `52bt`, `linuxtracker`, `torrent9` | Installs indexer definitions from Jackett commit `d0d23629` (2026-10-01) | nixpkgs ships Jackett 0.25.72 (2026-12-01). All three files changed upstream since the pinned commit (22 domain updates to `52bt`, 21 category updates to `linuxtracker`, a new `torrent9` domain), so the overrides now replace newer definitions with older ones. The `WorkingDirectory` that pointed Jackett at them went too, so the three stale files left under `/Storage/Services/Jackett/cardigann/definitions` are no longer loaded. |
| [`calibre-web-nextgen.nix`](../nix/5-modules/services/calibre-web-nextgen.nix) — the `flask-wtf` 1.2.2 overlay and the `package` override | Downgrades flask-wtf because nixpkgs marked 1.3.0 broken, and passes TechNet's `calibre` and `python313` in | nixpkgs' flask-wtf 1.3.0 no longer carries `broken` (wtforms is still 3.2.1). The upstream module's default package is built from the host's own `pkgs`, so the override added nothing. |
| [`vscodium.nix`](../nix/5-modules/apps/programming/vscodium.nix) — `poetry` with `doCheck = false` | Skipped poetry's tests | No reason was recorded, and nixpkgs' own poetry 2.5.3 comes from `cache.nixos.org`, so no tests run locally anyway |
| `calibre-web-nextgen` in [`flake.nix`](../flake.nix) | Pointed at the `BeatLink/Calibre-Web-NextGen` `feat/nix-services` branch | The flake and module merged upstream (new-usemame/Calibre-Web-NextGen#2411, 2026-11-15); the fork was 185 commits behind |

Cinnamon is no longer overridden at all, so it comes from `cache.nixos.org`. The `$program_PYTHONPATH` wrapper line went
because none of the installed spices benefited from it: weather@mockturtl's `AlertsWindow.py` and nvidia-monitor's
helper hardcode `/usr/bin/python3`, which NixOS does not have, and pomodoro's `kill-looping-sound.py` imports `pipes`,
which Python 3.13 removed. TechNet's own spices are installed into `~/.local/share/cinnamon` rather than the system
profile, because `xlet-settings.py` only looks there and in Cinnamon's own directory (fix proposed in
linuxmint/cinnamon#14231). The stock tray applets are no longer deleted; dconf keeps them off the panel.

## Still needed — upstream not fixed

### nixpkgs packaging gaps

| Site | Workaround | State upstream |
| --- | --- | --- |
| [`nvidia.nix`](../nix/4-platforms/gpu/nvidia.nix) | Gives `nvidia_drv.so` a runpath so Xorg finds `libnvidia-allocator.so.1` | `builder.sh` copies `nvidia_drv.so` with no `patchelf` |
| [`trilium.nix`](../nix/5-modules/services/trilium.nix) | Runs `trilium-server`'s fixup with patchelf 0.15.2 | The comment says nixpkgs#576397 does not cover it; not re-tested |
| [`steam.nix`](../nix/5-modules/apps/fun/steam.nix) | Adds `$lib/lib` to `libgamemodeauto.so`'s rpath | nixpkgs' gamemode 1.8.2 fixes the rpath of `gamemoded` and `gamemode-simulate-game` only |
| [`frigate.nix`](../nix/5-modules/services/frigate.nix) | Skips grain's `test_execution_summary_with_logging` | nixpkgs skips `…_with_no_logging`, a different test |
| [`hddtemp.nix`](../nix/5-modules/hardware/hddtemp.nix) | Turns off `enableStrictShellChecks` for hddtemp | The nixpkgs module still writes one `echo >> $file` per entry and still enables the check |
| [`nemo.nix`](../nix/5-modules/apps/system/nemo/nemo.nix) | Forces `GDK_BACKEND=x11` on nemo-preview | clutter-gtk is X11-only; no nixpkgs change |
| [`nemo.nix`](../nix/5-modules/apps/system/nemo/nemo.nix) | Puts a `gtkSupport = true` build of gst-plugins-good on the plugin path of `nemo-with-extensions`, so the preview pane plays video and audio | nixpkgs `08188e72` still defaults `gtkSupport` to false, and its nemo package adds only GStreamer's core and base plugins |
| [`nemo.nix`](../nix/5-modules/apps/system/nemo/nemo.nix), [`show_preview_pane.py`](../nix/5-modules/apps/system/nemo/show_preview_pane.py) | A nemo-python extension shows the preview pane once in each window, when a folder first opens in it, by running Nemo's `Show Hide Preview Pane` action through its shortcut; F7 hides it for that window. A tab dragged out into its own window gets the pane at its next folder change. Relies on `ignore-view-metadata=true` in [`org.nemo.dconf`](../nix/5-modules/apps/system/nemo/dconf/org.nemo.dconf): with it off, Nemo hides the pane again on a folder change | Nemo 6.8.7 has no setting to always show the pane, and opens it by itself only in Pictures, Videos and Music, and not at all with `ignore-view-metadata` on |
| [`modem.nix`](../nix/4-platforms/devices/pinephone/modem.nix) | Fetches QFirehose from the Wayback Machine first | mobile-nixos at the locked revision still points at `universe2.us`, which did not answer within 15s |
| [`sms.nix`](../nix/5-modules/apps/mobile/sms.nix), [`matrix.nix`](../nix/5-modules/services/matrix.nix) | Permit `olm-3.2.16` | nixpkgs still lists `knownVulnerabilities` for olm |
| [`atuin.nix`](../nix/5-modules/apps/shell/atuin.nix), `nixpkgs-atuin` in [`flake.nix`](../flake.nix) | Holds aarch64 hosts on an older atuin | Deliberate until the aarch64 hosts can take the newer history schema |
| [`phosh-pin.nix`](../nix/5-modules/mobile/phosh-pin.nix), `nixpkgs-phosh` in [`flake.nix`](../flake.nix) | Takes phosh and phosh-mobile-settings 0.59.0 from a fixed nixos-unstable revision | Deliberate: cache.nixos.org has their aarch64 builds, so deploys never compile them |

### Local patches not sent upstream

Every patch file is headed `From: TechNet <local>` or carries no header, so none is an upstream backport. All are
applied with `patches` or `--replace-fail`, so a nixpkgs bump that absorbs one fails the build rather than
double-applying.

| Package | Site | Fix |
| --- | --- | --- |
| NetworkManager 1.58.1 | [`network-manager.nix`](../nix/5-modules/mobile/network-manager.nix) | Leaves a WoWLAN Wi-Fi link up on resume |
| ModemManager 1.24.2 | [`modem.nix`](../nix/4-platforms/devices/pinephone/modem.nix) | A missing SIM no longer fails the modem |
| callaudiod 0.1.10 | [`phone.nix`](../nix/5-modules/apps/mobile/phone.nix) | Speaker/earpiece by switching the voice-call profile (upstream master still only switches the sink port); NULL `active_port` guard (upstream `fe87a926`, 2025-11-13, guards two of the four reads and is unreleased: the last tag is 0.1.99, and nixpkgs is still on 0.1.10) |
| lswt 2.0.0 | [`focus-boost.nix`](../nix/5-modules/mobile/focus-boost.nix) | Prefers the wlr toplevel protocol, which carries focus state |
| pix 3.4.14 | [`pix.nix`](../nix/5-modules/apps/tools/pix/pix.nix) | Animated WebP through gdk-pixbuf |

The NetworkManager, ModemManager, callaudiod and lswt fixes are general bugs, not TechNet policy, and
are candidates to send upstream; once merged and packaged, each patch drops.

### Build and platform workarounds

| Site | Workaround | Lasts until |
| --- | --- | --- |
| [`calls.nix`](../nix/5-modules/mobile/calls.nix) | `doCheck = false` for GNOME Calls | Its tests need nested user namespaces, which qemu-user cannot emulate; permanent while Thor builds on Odin |
| [`glass-xe.nix`](../nix/4-platforms/devices/glass-xe.nix) | armv7l cross-build overlays: emoji font from `buildPackages`, `luksmeta` with build-side asciidoc, clevis shebangs, `ncdu_1`, borg library prefixes | Each is a nixpkgs cross-compilation bug; none checked against upstream issues |
| [`clevis.nix`](../nix/5-modules/security/clevis.nix) | Tang connect timeout; clevis built against the patched systemd | Configuration, not a bug |
| [`linux-sidebar.nix`](../nix/5-modules/apps/tools/linux-sidebar.nix) | `WEBKIT_FORCE_VBLANK_TIMER=1` | WebKit dividing by a 0Hz refresh rate on an unlit output |
| [`webkit.nix`](../nix/5-modules/mobile/webkit.nix) | Accelerated compositing off on Thor | The Mali-400 has no GL context GTK4 can use; permanent on that GPU |
| [`vlc.nix`](../nix/5-modules/apps/fun/vlc.nix) | `--avcodec-hw=none` | The session renders on the GPU VA-API decodes on |
| [`rock64.nix`](../nix/4-platforms/boards/rock64.nix) | Device-tree overlays for the watchdog and USB | Board hardware; permanent |
| [`keyboard.nix`](../nix/4-platforms/devices/pinephone/keyboard.nix) | No PinePhone keyboard module declared | mobile-nixos enabling `CONFIG_KEYBOARD_PINEPHONE` (see TODO.md) |

## Packages built in this flake

Claude Desktop was built here too, from Anthropic's .deb; it was dropped in the same change, since Claude Code covers its use on Odin.

None of these is in nixpkgs at the pinned revision (searched `pkgs/by-name` and `pkgs/top-level`).

| Package | Site | Nearest thing upstream |
| --- | --- | --- |
| Nitrox 1.8.1.0 | [`nitrox.nix`](../nix/5-modules/apps/fun/nitrox.nix) | None |
| PolyStrata 0.2.20-poly.12 | [`codex.nix`](../nix/5-modules/apps/core/codex.nix) | None |
| stremio-web 5.0.0-beta.40 | [`stremio.nix`](../nix/5-modules/services/stremio.nix) | `stremio-service` (already used for the server) and `stremio-linux-shell`; no web build |
| MQTTX web 1.12.1 | [`mosquitto.nix`](../nix/5-modules/services/mosquitto.nix) | `mqttx` is the Electron desktop app; `mqttx-cli` the CLI. Neither serves the web build |
| pinephone-keyboard tools | [`keyboard-firmware.nix`](../nix/4-platforms/devices/pinephone/keyboard-firmware.nix) | None |
| QFirehose | [`modem.nix`](../nix/4-platforms/devices/pinephone/modem.nix) | mobile-nixos only |
| Hyprland helper scripts (`hypr-edge-snap`, `hypr-lid`, `hypr-show-desktop`, `hypr-on-mains`, `hypr-event-sounds`) | [`hyprland/`](../nix/5-modules/desktop/hyprland) | TechNet's own |

`llama-cpp` in [`codex.nix`](../nix/5-modules/apps/core/codex.nix) is overridden for CUDA at a single architecture
(8.6). nixpkgs now has `llama-cpp-cuda`, but it builds every architecture and is unfree, so it would not come from
`cache.nixos.org` either; the override stays the shorter build.

### Flake inputs that package something

| Input | nixpkgs | Note |
| --- | --- | --- |
| `claude-code` | `claude-code` exists | Kept on purpose for claude-code.cachix.org and faster releases ([`claude.nix`](../nix/5-modules/apps/programming/claude.nix)) |
| `calibre-web-nextgen` | `calibre-web` exists | A different project; the input now tracks upstream's own flake |
| `comet` | none | Points at `BeatLink/comet` `nix-packaging`, 1 commit ahead of and 30 behind `g0ldyy/comet`; upstream has no Nix packaging yet |
| `web-greeter` | none (no `web-greeter` or `nody-greeter`) | `BeatLink/web-greeter` `nix-flake` branch; JezerM/web-greeter has no flake |
| `lnxlink`, `atuin-web`, `gmusicbrowser`, `playitslowly`, `nemo-trilium`, `linux-sidebar`, `app-separators`, `waypipe-desktop`, `tray-drawer` | none | — |
| `nixos-plymouth` | — | Pinned to `33b308bf` for the phone theme's throbber frames; permanent |
| `x-*`, `codex`, `context`, `nixtool`, `battletime`, `pinephone-*`, `battery-guardian`, `glass`, `wpe-node` | — | First-party or device-specific |
