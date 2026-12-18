# Port Maps

Ports used by Heimdall's services, grouped by category. Values are taken from
the service definitions under `nix/5-modules/services/`. Most web UIs listen on
localhost and are reached through nginx (443) via their `*.heimdall.technet`
vhost; the "Port" column is the upstream/service port nginx proxies to.

A few vhosts proxy to another TechNet host over WireGuard rather than to
loopback. Those carry the upstream's `10.100.100.0/24` address in the Notes
column, and their service definition lives in that host's own directory.

## Reverse Proxy

| Service | Port | Notes |
|---------|------|-------|
| Nginx (HTTP)  | 80  | Redirects to HTTPS |
| Nginx (HTTPS) | 443 | Front door for all `*.heimdall.technet` vhosts |
| Authelia      | 9091 | 127.0.0.1; auth.heimdall.technet — sign-in for vhosts with `authelia` on |

## Communication

| Service | Port | Vhost / Notes |
|---------|------|---------------|
| Synapse (Matrix)       | 8008  | 127.0.0.1; matrix.heimdall.technet — client API only, federation off |
| mautrix-whatsapp       | 29318 | 127.0.0.1 |
| mautrix-discord        | 29334 | 127.0.0.1 |
| Dovecot (IMAP)         | 143   | 127.0.0.1 |
| Dovecot (IMAP over TLS) | 993  | nginx `stream`, proxied to 143; mail.heimdall.technet |
| Postfix (submission)   | 587   | 127.0.0.1; sign-in required, relays through Gmail or Outlook |
| Postfix (submission over TLS) | 465 | nginx `stream`, proxied to 587; mail.heimdall.technet |
| Roundcube (webmail)    | —     | php-fpm via nginx; mail.heimdall.technet |

## Monitoring

| Service | Port | Vhost |
|---------|------|-------|
| Homepage     | 9610 | dashboard.heimdall.technet |
| X-Monitor        | 9611 | monitor.heimdall.technet — also serves the agent WebSocket at `/api/agent/ws`; Heimdall's own agent dials `ws://127.0.0.1:9611`, every other host `wss://monitor.heimdall.technet` through nginx |
| X-Backups        | 7710 | backups.heimdall.technet |

## Networking / DNS

| Service | Port | Notes |
|---------|------|-------|
| Pi-hole (web/FTL)        | 9018 | pi-hole.heimdall.technet |
| Unbound (recursive DNS)  | 5335 | 10.100.100.1 / 127.0.0.1 |

## Home Automation

| Service | Port | Vhost / Notes |
|---------|------|---------------|
| Home Assistant | 8123 | home-assistant.heimdall.technet |
| Frigate        | 9310 | 127.0.0.1; frigate.heimdall.technet |
| ESPHome        | 6052 | esphome.heimdall.technet |
| ESPHome remote build server | 6055 | 127.0.0.1; started by the nixpkgs module, unused |
<!-- | Traccar        | 9280 | traccar.heimdall.technet | (switched off) -->
| Mosquitto MQTT | 1883 | 127.0.0.1; broker |
| Mosquitto (MQTT over TLS) | 8883 | nginx `stream`, proxied to 1883; mqtt.heimdall.technet |
| Mosquitto (websockets) | 9320 | 127.0.0.1; proxied at /mqtt on the vhost below |
| MQTTX Web | — | Static files served by nginx; mqtt-web.heimdall.technet |

## Fun & Media

| Service | Port | Vhost / Notes |
|---------|------|---------------|
| Calibre Web  | 8083 | calibre-web.heimdall.technet |
| FreshRSS     | —    | freshrss (php-fpm via nginx) |
| Jackett      | 9117 | jackett.heimdall.technet |
| Comet (Stremio addon) | 9119 | 127.0.0.1; comet.heimdall.technet |
| Stremio (Web UI)       | —    | stremio.heimdall.technet (static files) |
| Stremio Server         | 11470 | stremio-server.heimdall.technet |
| qBittorrent (Web UI)   | 9050 | qbittorrent.heimdall.technet |
| qBittorrent (torrents) | 6881 | TCP + UDP |
| VLC (telnet)  | 4212 | 127.0.0.1; headless audio control for Home Assistant |
| Music Assistant (Web UI/API) | 8095 | music-assistant.heimdall.technet; Home Assistant audio playback |
| Music Assistant (stream) | 8097 | squeezelite pulls audio here over loopback |
| Music Assistant (slimproto) | 3483, 9000, 9090 | squeezelite control; firewall closed |

## TechNet

| Service | Port | Vhost / Notes |
|---------|------|---------------|
| Attic (binary cache) | 9400 | 127.0.0.1; attic.heimdall.technet |
| Atuin (shell history sync) | 9410 | 127.0.0.1; atuin.heimdall.technet — API only, no web UI |
| Atuin Web (history browser) | 9411 | 127.0.0.1; atuin-web.heimdall.technet |

## Personal Info & Files

| Service | Port | Vhost / Notes |
|---------|------|---------------|
| Trilium      | 8080 | trilium.heimdall.technet |
| Radicale     | 5232 | 127.0.0.1; radicale.heimdall.technet |
| Syncthing (Web UI)   | 8384  | syncthing.heimdall.technet |
| Syncthing (transfer) | 22000 | Default sync ports |
| Syncthing on Odin      | 443 | Odin's own nginx; syncthing.odin.technet |
| Trilium on Odin        | 443 | Odin's own nginx to 37840; trilium.odin.technet |
| IR Blaster on Ragnarok | 443 | Ragnarok's own nginx to 9620; ir-blaster.ragnarok.technet |
| IR Learn on Ragnarok   | 443 | Ragnarok's own nginx to 9621; ir-learn.ragnarok.technet |
| BlockURL     | 9001 | blockurl.heimdall.technet |
| X-Tasks      | 9002 | tasks.heimdall.technet |
| X-Fitness    | 9003 | fitness.heimdall.technet |
| X-Movies     | 9004 | movies.heimdall.technet; sync 27751 TCP and UDP |
| X-Music      | 9007 | music.heimdall.technet |
| X-Books      | 9009 | books.heimdall.technet; sync 27811 TCP and UDP |
| X-Games      | 9010 | games.heimdall.technet; sync 27821 TCP and UDP |

## X-Monitor Reachability Checks

X-Monitor's `ports` monitor on Heimdall (`heimdall-ports`) probes these endpoints
from Heimdall to confirm the web stack is reachable:

* Nginx (front door) - localhost:443
* Home Assistant - https://home-assistant.heimdall.technet
* Pi-hole - http://127.0.0.1:9018/login
* Homepage - https://dashboard.heimdall.technet
* Jackett - http://127.0.0.1:9117/health
* Comet - https://comet.heimdall.technet/health
* Stremio - https://stremio.heimdall.technet
* Stremio Server - https://stremio-server.heimdall.technet/heartbeat
* Atuin - https://atuin.heimdall.technet/healthz
* Atuin Web - http://127.0.0.1:9411/healthz

Beyond that generic reachability probe, a few services get a dedicated
app-aware X-Monitor plugin that checks the service is actually doing its job, not
just answering:

* Pi-hole (`heimdall-pihole-dns`) - block rate + gravity age via the FTL API
* qBittorrent (`heimdall-qbittorrent-transfers`) - transfer/connection health via the WebUI API
* Unbound (`heimdall-unbound-resolution`) - live query + SERVFAIL rate via `unbound-control`
* Mosquitto (`heimdall-mosquitto-delivery`) - publish/subscribe round trip on a dedicated `x-monitor` MQTT user
* Frigate (`heimdall-frigate-cameras`) - per-camera `connection_quality` via the internal (unauthenticated, loopback-only) API
<!-- * Traccar (`heimdall-traccar-devices`) - device staleness via `/api/devices`, using a dedicated read-only account created once by hand (switched off) -->
* FreshRSS (`heimdall-freshrss-feeds`) - per-feed refresh staleness via the Fever API
* Trilium (`heimdall-trilium-activity`) - note write-activity staleness via ETAPI metrics, using a token created once by hand
* Radicale (`heimdall-radicale-webdav`) - live PROPFIND via a dedicated `x-monitor` htpasswd account
* Syncthing (`heimdall-syncthing-health`) - folder sync state + device connectivity via the REST API
* Calibre Web (`heimdall-calibre-web-library`) - live OPDS feed request via a dedicated account created once by hand
* Blockurl (`heimdall-blockurl-database`) - blocklist database non-emptiness via its own API

A few of these (FreshRSS, Trilium, Calibre Web) authenticate as an
account or token that has no declarative provisioning in the underlying app —
each has a one-time manual setup step documented in its own `.nix` file and a
placeholder sops secret to fill in afterward.
