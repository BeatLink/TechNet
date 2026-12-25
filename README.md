# TechNet

<a href="https://liberapay.com/BeatLink/donate"><img alt="Donate using Liberapay" src="https://liberapay.com/assets/widgets/donate.svg"></a> <a href="https://ko-fi.com/I4V52ANK6N"><img alt="Support me on Ko-fi" src="https://ko-fi.com/img/githubbutton_sm.svg"></a>

The TechNet is my personal network of computing devices, all connected via a WireGuard VPN network.

[![Bump flake.lock](https://github.com/BeatLink/TechNet/actions/workflows/main.yml/badge.svg)](https://github.com/BeatLink/TechNet/actions/workflows/main.yml)

## Hosts

Configured by this repo, one flake output each:

| Host                        | Role                                                 | Platform          | Config                                   |
| --------------------------- | ---------------------------------------------------- | ----------------- | ---------------------------------------- |
| [Heimdall](docs/heimdall.md) | Server — WireGuard hub, DNS, services, binary cache | `x86_64-linux`  | [`Heimdall`](nix/1-hosts/Heimdall)       |
| [Odin](docs/odin.md)         | Laptop — workstation, deploy host, tang server      | `x86_64-linux`  | [`Odin`](nix/1-hosts/Odin)               |
| [Ragnarok](docs/ragnarok.md) | Backup server — ThinkCentre M710q, off site         | `x86_64-linux`  | [`Ragnarok`](nix/1-hosts/Ragnarok)       |
| [Thor](docs/thor.md)         | PinePhone                                            | `aarch64-linux` | [`Thor`](nix/1-hosts/Thor)               |
| [Rock64](docs/rock64.md)     | Spare SBC — basic system, not deployed               | `aarch64-linux` | [`Rock64`](nix/1-hosts/Rock64)           |
| [Freya](docs/glass.md)       | Google Glass Explorer Edition                        | `armv7l-linux`  | [`Freya`](nix/1-hosts/Freya)             |

Every host also takes the shared modules in [`5-modules`](nix/5-modules), switched on by its folder under [`1-hosts`](nix/1-hosts).

## Other devices

On the network, but not configured from here:

- **Hela** — tablet. [`4-tablet`](nix/4-tablet) is a placeholder.
- **[ThorX](docs/thorx.md)** — Android phone. Its Syncthing is configured on the device,
  and Odin reaches it over adb on a fixed port.
- **[Loki](docs/smartwatch.md)** — PineTime smart watch, bio-monitor and TechNet
  remote control. Pairs over Bluetooth rather than joining the tunnel.
- **[Google Glass](docs/glass.md)** — Explorer Edition, rooted on XE24, linked
  to the phone by GlassLink.
- **Home automation** — ESPHome lights, sensors, an IR bridge and two smart
  sockets, defined under
  [`nix/1-hosts/IoT`](nix/1-hosts/IoT)
  and addressed in [Architecture](docs/architecture.md#addresses).

Off the network entirely: a tech kit of computer repair tools, peripherals and
accessories.

## Documentation

- [Architecture](docs/architecture.md) — filesystem paradigm and network
  addressing, common to every host
- [Conventions](docs/conventions.md) — how the Nix is written, and the
  configuration traps that shape it
- [Deploying](docs/deploying.md) — how X-Nix deploys, what to check before
  landing and after a switch, and CI
- [Installing](docs/installing.md) — install traps common to every host
- [Certificates](docs/certificates.md) — the fleet's own certificate authority and
  the scripts that make its root and host certificates
- [Home automation](docs/home-automation.md) — Home Assistant, ESPHome and
  Frigate
- [Backups](docs/backups.md) — borg locking and Vorta traps
- [Backup map](docs/backup-map.html) — which data each host backs up to which
  borg repository, today and once Odin's Vorta merge is finished; open it in a
  browser
- [Upstream audit](docs/upstream-audit.md) — packages built here, overlays,
  local patches and workarounds, and which ones nixpkgs has caught up with
- [Tow-Boot](docs/tow-boot.md) — the firmware fork Thor and the Rock64 boot
  through, and how to build and deploy it
- [Thor — Firefox tuning](docs/thor-firefox.md)
- [Thor — waypipe apps](docs/thor-waypipe-apps.md) — which of Odin's
  applications are worth a launcher on the phone, and why
