# Ragnarok — backup server

|          |                                                                                     |
| -------- | ----------------------------------------------------------------------------------- |
| Device   | Lenovo ThinkCentre M710q Tiny, the same model as [Heimdall](heimdall.md)            |
| Platform | `x86_64-linux`                                                                      |
| Modules  | [`nix/1-hosts/Ragnarok`](../nix/1-hosts/Ragnarok) |
| Address  | `ragnarok.technet`, `10.100.100.6` over WireGuard, `192.168.0.7` on the LAN         |

Ragnarok is the machine whose job is to hold backups. It is a WireGuard client,
dialling in to Heimdall. It receives borg backups from Heimdall and Odin.

It ran on a Pine64 [Rock64](rock64.md) until 2026-11-21, when the Acer, which
had been Heimdall, took the role over. The backup drive moved across as it
was, so its layout and much of the history on this page come from the Rock64.
On 2026-11-22 the root moved to Heimdall's old 64 GB Dogfish SSD and the backup
drive went into the laptop's internal bay. On 2026-12-24 a ThinkCentre M710q
took over, and the Acer went on [standby](#standby-machine-acer-aspire-e5-575).

## Hardware

The machine's own settings are the `thinkcentreM710q` platform,
[`thinkcentre-m710q.nix`](../nix/4-platforms/devices/thinkcentre-m710q.nix).
Settings that belong to the drives stay in the host folder.

It has an Intel Core i3-7100T, 16 GB of RAM and two drives:

| Use          | Drive                            | Identifier                                 |
| ------------ | -------------------------------- | ------------------------------------------ |
| NixOS        | 64 GB Dogfish M.2 SATA SSD       | `ata-Dogfish_SSD_64GB_5E56255506071556041` |
| Backup drive | 1 TB 2.5" SATA HDD, `MQ04ABF100` | `wwn-0x5000039846201b6d`                   |

The M710q has one 2.5" SATA bay, and its M.2 slot takes NVMe only
([Heimdall](heimdall.md#hardware)), so the Dogfish
is in a USB enclosure until an NVMe drive replaces it.
The AHCI, NVMe and USB storage drivers are all in the initrd, so the root drive
can be on any of them. The backup drive is a Toshiba MQ04ABF100, 5400 rpm and
drive-managed SMR (`smartctl` reports "Device managed zones").

[`hardware.nix`](../nix/1-hosts/Ragnarok/hardware.nix)
matches the backup drive by serial and gives it a three-minute command timeout,
because the shingled drive pauses for long stretches while rewriting. It also
turns the write cache off on every spinning disk as it appears, so a power cut
cannot lose writes the drive has acknowledged. Drives turn the cache back on at
each power-up, which is why this is a udev rule rather than a one-off setting.
Writes are slower without the cache.

[`ethernet.nix`](../nix/5-modules/networking/ethernet.nix) renames the
wired NIC to `lan0` by type and takes its address by DHCP. `e1000e`, the driver
of Heimdall's Intel I219-V, is in the initrd so the tunnel has a link to run
over. Pi-hole on Heimdall serves DHCP for the LAN and reserves `192.168.0.7` for
the MAC in [`identity.nix`](../nix/1-hosts/Ragnarok/identity.nix). The initrd
and the booted system each ask for a lease under a different client ID; a reservation matches on the
MAC, so both get the same address.

That MAC is made up, and `technet.networking.ethernet.assignMac` puts it on the
NIC at boot. The one stored in the NIC, `00:23:24:df:00:10`, is also Heimdall's,
as are the serial number and the product UUID, all read from both machines on
2026-12-25. With the same MAC on one LAN, both would lose their connection.

The CMOS battery was replaced on 2026-12-25. The reset clock that came with it
stopped the unlock: the initrd ran on systemd's built-in date, 2026-11-05, and
WireGuard refuses a handshake dated before the last one it took from that peer,
so Heimdall ignored Ragnarok and Tang was out of reach.
[`initrd-clock.nix`](../nix/5-modules/networking/initrd-clock.nix) now sets the
clock over NTP in the initrd. If the tunnel is ever refused this way again,
removing Ragnarok's peer on Heimdall with `wg set wireguard0 peer <key> remove`
and adding it back with its allowed address and keepalive clears the old date.

### Wake-on-LAN

`technet.networking.ethernet.wakeOnLan` turns on waking by magic packet at
every boot, because the setting does not survive one. It is untested on the
M710q; the Acer's results are [below](#standby-machine-acer-aspire-e5-575).

### Standby machine: Acer Aspire E5-575

The Acer ran as Ragnarok from 2026-11-21 to 2026-12-24 and is on standby, to
become a [media center](#media-services-moving-to-the-acer).
Its configuration is the `aspireE5575` platform,
[`aspire-e5-575.nix`](../nix/4-platforms/devices/aspire-e5-575.nix), which no
host enables while it is on standby. To put it back, move the drives across,
enable `platforms.devices.aspireE5575` in place of `thinkcentreM710q` in
[`default.nix`](../nix/1-hosts/Ragnarok/default.nix), and set
`addresses.mac` in [`identity.nix`](../nix/1-hosts/Ragnarok/identity.nix) to
the MAC below.

| Part     | Device                                | Driver             |
| -------- | ------------------------------------- | ------------------ |
| CPU      | Intel Core i3-7100U, 12 GB RAM        |                    |
| Ethernet | Realtek RTL8411B, `a8:1e:84:32:4d:ca` | `r8169`            |
| Watchdog | Intel PCH TCO timer                   | `iTCO_wdt`, unused |
| Clock    | CMOS clock with its own battery       | `rtc_cmos`         |

It has three SATA ports, all 6.0 Gbps: the internal 2.5" bay (`ata1`), which
held the backup drive, the M.2 slot (`ata3`), which takes M.2 SATA and held the
Dogfish, and the DVD-bay caddy.

It runs with its lid shut: logind ignores the lid switch, so closing it does not
suspend the machine, and the console blanks the built-in panel after a minute.
There is no battery fitted, so a power cut is a hard power-off.

The firmware breaks if EFI variables are written, which is why
`boot.loader.efi.canTouchEfiVariables` stays false and the machine boots the
loader from the drive's fallback path.

A Wake-on-LAN packet starts it after a clean shutdown with mains power still on,
tested on 2026-12-24. It does not start it after a power cut, even with waking
on beforehand.

#### Opening the BIOS Advanced menu

The Acer's BIOS (V1.47) hides its Advanced menu. To show it:

1. Power off the system.
2. Hold `Fn`+`Tab`.
3. Power on the system while releasing `Fn`+`Tab`. Let go of `Fn`+`Tab` just
   before the power button, with both released within 1–2 seconds.
4. Immediately press `F2` repeatedly until the BIOS opens.

## Freeze recovery

[`watchdog.nix`](../nix/5-modules/system/watchdog.nix)
reboots a frozen machine through softdog, the kernel's software watchdog, which
systemd feeds every 30s. Softdog loads from the initrd and so is
`/dev/watchdog0`, ahead of the chipset's own TCO timer, which is left unused.

Softdog runs on a kernel timer, so a lockup hard enough to stop timers is not
recovered. The `hung_task`, `softlockup` and `hardlockup` panic sysctls and
`panic=10` cover what they can of that gap.

Nothing is sent over the network, since log lines can carry sensitive detail.
Everything goes to the persistent journal, which syncs to disk every five
seconds so a hard lockup loses little, and `memory-trail` logs memory use to it
every five seconds.

## Root drive

The root drive is btrfs subvolumes inside one LUKS container, `cryptroot`,
selected by `technet.filesystems.root.backend = "btrfs-luks"` in
[`nix/1-hosts/Ragnarok`](../nix/1-hosts/Ragnarok/default.nix),
on the 64 GB Dogfish SSD. Swap is an 8 GiB swapfile on its own `@swap`
subvolume, mounted at `/swap`, so it sits inside the LUKS container and outside
the `@root` rollback.
[`swap.nix`](../nix/5-modules/filesystems/swap.nix) puts zswap in front of it
in place of the fleet's zram. disko only creates the swapfile at format time;
the one in use was made by hand on 2026-11-24 with
`btrfs filesystem mkswapfile --size 8G`. The layout
was chosen for the Rock64, whose CPU ran OpenZFS's own AES-GCM as generic C
(see [Rock64](rock64.md#storage)); it came across unchanged, and moving this
host back to ZFS would mean a reformat. Nothing on this host is ZFS.

`btrfs-scrub@-.timer` and `btrfs-scrub@Storage.timer` scrub both filesystems
monthly.

## Backup drive

The backup drive is a single LUKS2 container holding one btrfs filesystem with
`single` data and `dup` metadata, and a single subvolume `@storage` mounted at
`/Storage`. Data is not duplicated because the drive is only 931.5 GiB: a data
checksum failure is detected and *not* repairable, so the borg repositories
depend on `borg check` and on the source hosts' own copies.

|               |                                                                                                    |
| ------------- | -------------------------------------------------------------------------------------------------- |
| device        | `TOSHIBA MQ04ABF100`, serial `18BPSDNPS`                                                           |
| partition     | GPT, one partition, partlabel `ragnarok-cryptstorage`                                              |
| PARTUUID      | `aab1ed81-fd80-4196-a297-cb29997c6c74`                                                             |
| LUKS          | LUKS2, `aes-xts-plain64`, 512-bit key, **4096-byte sectors**                                       |
| LUKS KDF      | argon2id, 15 passes, 256 MiB, 4 threads                                                            |
| LUKS UUID     | `b082b5ff-a7b0-4df1-b938-bf2a47933ff2`                                                             |
| mapper name   | `cryptstorage`                                                                                     |
| btrfs         | `-d single -m dup` (mkfs defaults), label `RagnarokStorage`, crc32c                                |
| btrfs UUID    | `3eb7febe-5dd3-4fbe-b08d-f5c0c0b7dd49`                                                             |
| subvolume     | `@storage`                                                                                         |
| mount options | `compress=zstd,noatime,nofail`                                                                     |
| discard       | off                                                                                                |

`/Storage/Backups` holds one borg repository per source host.

### Mounting

[`btrfs-luks.nix`](../nix/5-modules/filesystems/data/btrfs-luks.nix) opens the
container in the initrd as `cryptstorage`, with `nofail`, and mounts `/Storage`
with `nofail` and a 90 s device timeout, so a missing drive does not stop the
boot. The timeout waits on the clevis unlock, which takes about 35 s, not on
the disk. Nothing retries a missed unlock after boot; unlock by hand and start
`Storage.mount` if it happens.

### Storage guard

On 2026-11-21, while `/Storage` was not mounted, Syncthing built a fresh config
in the empty mountpoint and started syncing every folder onto the root SSD.
Since then everything that writes under `/Storage` is bound to the mount:

- `storage-directories` and each `borgbackup-repo-*` unit carry `RequiresMountsFor=/Storage`, so with the
  drive missing they fail instead of writing to the root drive.
- The tmpfiles rules under `/Storage` are taken out of the boot-time and
  switch-time `systemd-tmpfiles` runs and applied by `storage-directories`,
  which needs the mount.
- Those rules include each Home Manager persistence directory under
  `/Storage`, owned by its user. Impermanence creates them only at
  activation, so when `/Storage` mounts later, systemd creates each bind
  mount's source as root instead and the user cannot write to it.

### Creating it

The passphrase is the host's `ragnarok_encryption_key`, and should stay that way: it is
what `rebind-clevis` presents when it adds the tang binding, and what lets one
typed passphrase open both containers at the console.

```sh
# On Odin, from the TechNet checkout:
sops -d --extract '["ragnarok_encryption_key"]' secrets/admin/nixtool.yaml | ssh ragnarok.technet sudo install -m 600 /dev/stdin /tmp/dk.key

# Both partition ends must land on 4096-byte boundaries -- see below
# sgdisk and partprobe are not installed: run these from `sudo nix shell nixpkgs#gptfdisk nixpkgs#parted`
TOTAL=$(sudo blockdev --getsz /dev/sdX)
LAST=$((TOTAL - 34)); END=$((LAST - ((LAST - 7) % 8)))
sudo sgdisk --zap-all /dev/sdX
sudo sgdisk --new=1:2048:$END --typecode=1:8309 --change-name=1:ragnarok-cryptstorage /dev/sdX
sudo partprobe /dev/sdX && sudo udevadm settle
sudo wipefs -a /dev/sdX1

sudo cryptsetup luksFormat --type luks2 --sector-size 4096 \
    --pbkdf argon2id --pbkdf-memory 262144 --pbkdf-parallel 4 \
    --batch-mode --key-file /tmp/dk.key /dev/sdX1
sudo cryptsetup open --key-file /tmp/dk.key /dev/sdX1 cryptstorage

sudo mkfs.btrfs -L RagnarokStorage /dev/mapper/cryptstorage
sudo mount /dev/mapper/cryptstorage /mnt/newstorage
sudo btrfs subvolume create /mnt/newstorage/@storage
sudo umount /mnt/newstorage
sudo mount -o subvol=@storage,compress=zstd,noatime /dev/mapper/cryptstorage /mnt/newstorage
```

A new container gets a new PARTUUID, which
Ragnarok's [host module](../nix/1-hosts/Ragnarok/default.nix) names, and
its tang binding from `rebind-clevis-fleet Ragnarok` on Odin.

Things that are not obvious:

**4096-byte sectors, and the alignment arithmetic.** The drive reports
`4096-byte physical blocks`, but `cryptsetup` defaults to 512-byte sectors,
which makes dm-crypt read-modify-write every partial block. Asking for
`--sector-size 4096` then fails with *"Device size is not aligned to requested
sector size"* unless the partition is a whole number of 4 KiB blocks. `sgdisk`
aligns the *start* to 1 MiB by default but ends the partition at the last usable
sector, which generally is not aligned. With `start = 2048`, the size is a
multiple of 8 sectors only when `end ≡ 7 (mod 8)` — which is what the `END`
arithmetic above produces.

**Verify, do not trust a chained `echo`.** `cryptsetup ... | tail` reports
`tail`'s exit status, so a `&& echo OK` after a pipeline will happily print OK
over a failed format. Check `$?` on the command itself, or `cryptsetup luksDump`
afterwards.

**Copying the backup tree needs `--numeric-ids`.** `borg` is uid 999 here and
999 is `colord` on Odin, so an `rsync` by name rewrites ownership of the whole
tree. Use `rsync -aHAX --numeric-ids`, and `--delete-before` when refreshing a
stale copy, because borg compacts and the old segments have to go before the
new ones land.

## Backups

Borg is configured in [`borg-server.nix`](../nix/5-modules/services/borg-server.nix):
one repository per source host, `/Storage/Backups/Heimdall` and
`/Storage/Backups/Odin`, each authorised only for that host's own borg key. The
`Z` tmpfiles rule there keeps the whole tree owned by `borg`.

The backups, prunes, compacts and checks are driven by X-Backups on Heimdall
([`x-backups.nix`](../nix/5-modules/services/x-backups.nix)) as the
`heimdall-ragnarok` and `odin-ragnarok` repositories, which also hold the
weekly repository and archive checks and the monthly extract and
`--verify-data` checks.

btrfs cannot stand in for those checks. A segment whose bytes were already
wrong when borg handed them over checksums clean at the filesystem layer, which
is how a `Segment entry checksum mismatch` sat undetected in this repository
from 2026-09-06 until a borg check found it.

## Unlocking

Both containers are made with the same passphrase, `ragnarok_encryption_key`
in `secrets/admin/nixtool.yaml`, and each carries a clevis binding to Odin's
tang server in its LUKS2 header, written by `rebind-clevis-fleet Ragnarok` on Odin
through [`clevis.nix`](../nix/5-modules/security/clevis.nix). At boot,
systemd-cryptsetup puts up a password prompt for each container as its disk
appears, and three things can answer it:

- **The console.** Plymouth shows the prompt on the attached screen.
- **The initrd sshd.** `ssh ragnarok-boot` reaches it over WireGuard at
  `10.100.100.6`, or on the LAN at `192.168.0.7`; logging in runs the password
  agent first and drops to bash once nothing is pending.
- **Tang.** nixpkgs' `boot.initrd.clevisLuksAskpass` runs clevis' own
  askpass loop, which watches the prompts and answers them from the header
  bindings. It retries for as long as a prompt is pending and reaches Odin
  through the tunnel at `10.100.100.2` or on the LAN at `192.168.0.3`. It never
  touches the cryptsetup unit, so the prompt stays open for the other two the
  whole time.

Typing the passphrase once is enough: systemd-cryptsetup caches an entered
passphrase in the kernel keyring, and the other container's prompt re-checks
the keyring the moment the first is answered.

Odin's tang only serves while it has been switched on from Odin's panel applet,
so Ragnarok **will not unlock on its own** unless that is on, or someone types.
The WireGuard recovery loop from the shared module restarts networkd from 45s
into the initrd if the tunnel is not carrying traffic, so a tunnel that came up
before DNS did is not a dead end. A backup drive that missed the initrd stays
locked until someone unlocks it.

`rebind-clevis-fleet Ragnarok` on Odin rebinds both headers against the current tang
keys and is also how a fresh container gets its first binding; it needs tang
reachable. `clevis luks list -d <device>` shows the binding, and
`journalctl -b -u clevis-luks-askpass` shows what askpass did during the boot.

## Media services, moving to the Acer

Ragnarok holds backups only since 2026-12-25. The media services and the IR
blaster it ran until then are off and are to run on the Acer Aspire, as a media
center that depends on nothing else in the TechNet. The modules stay in the
tree, and the old state stays on the backup drive under `/Storage/Services` and
`/Storage/Media`. The `ragnarok.technet` names below no longer answer.

- **Jellyfin** ([`jellyfin.nix`](../nix/5-modules/services/jellyfin.nix)) keeps its state in
  `/Storage/Services/Jellyfin` and reads the library from `/Storage/Media`, which carries a `.nobackup` marker.
  It transcodes through VA-API on the Intel GPU (`iHD`, from the `gpu.intel` platform) and answers as
  `jellyfin.ragnarok.technet`.
- **Dispatcharr** ([`dispatcharr.nix`](../nix/5-modules/services/dispatcharr.nix)) manages IPTV playlists and EPG
  and appears to Jellyfin as an HDHomeRun tuner. Upstream ships only a Docker image, so it is built from source in
  [`nix/6-lib/dispatcharr`](../nix/6-lib/dispatcharr) and the image's processes run as units: `dispatcharr`
  (uWSGI with gevent, the web app and stream proxy, loopback port 5656), `dispatcharr-daphne` (websockets, 8001),
  `dispatcharr-celery`, `dispatcharr-celery-dvr` and `dispatcharr-celery-beat`, with `dispatcharr-setup` running the
  migrations first. Its database is `dispatcharr` in the host's PostgreSQL under `/Storage/Services/PostgreSQL`,
  reached over the socket by peer auth, and its broker is `redis-dispatcharr` on loopback port 6390. The app
  hardcodes `/data`, so each unit bind-mounts `/Storage/Services/Dispatcharr` there; the Django secret key is
  generated into `/data/jwt` on first start. It answers as `dispatcharr.ragnarok.technet`.
- **The TV** runs Jellyfin Desktop in TV mode under cage on tty1, as the `kiosk` user
  ([`media-kiosk.nix`](../nix/5-modules/desktop/media-kiosk.nix)), restarting if it exits. Before each start the
  default profile's `main.userWebClient` is set to `http://127.0.0.1:8096`, so it connects straight to the local
  server instead of asking for an address. The kiosk's home, which holds the signed-in session, is kept in
  `/Storage/Services/Media-Kiosk`. Audio goes through PipeWire in the kiosk's user session.

### IR blaster

[`ir-blaster.nix`](../nix/5-modules/services/ir-blaster.nix) runs
`ir-blaster` and `ir-learn` from
[IR-Experiments](https://github.com/BeatLink/IR-Experiments), whose README covers
the wiring and the API. `ir-blaster` sends from a CH340 (`1a86:7523`) USB serial
adapter's TX pin driving a three-wire emitter on 5 V, and keeps its codes in
`/Storage/Services/IR-Blaster`. `ir-learn` hears a receiver eye on the USB sound
card's microphone input. Both answer over WireGuard only, as
`ir-blaster.ragnarok.technet` and `ir-learn.ragnarok.technet`.

## Planned move

Ragnarok is to move to another house as the off-site backup. The move waits on
the backup drive: the repositories have to be repaired and checked clean first,
and the checksum errors that continue after the 2026-11-22 scrub have to be
explained.
There it has to unlock unattended, which today depends on Odin's tang being
switched on and reachable over WireGuard; until that changes, a reboot there
waits on the console or on someone answering over `ssh ragnarok-boot`.

## Reinstalling

The root SSD can be taken out and reinstalled from Odin with disko and
`nixos-install`, as it was on 2026-09-09 and again onto the Dogfish on
2026-11-22 with
[`install-ragnarok-dogfish.sh`](../scripts/install-ragnarok-dogfish.sh). Before
wiping it, copy `/persistent` off:

- `etc/ssh/`, the host and initrd host keys; sops decrypts this host's secrets
  with the host key, and the initrd secrets are appended at install time.
- `var/lib/nixos/uid-map`, which records `borg` at uid 999. Lose it and a fresh
  install can give `borg` another uid, after which the `Z` rule in
  [`borg-server.nix`](../nix/5-modules/services/borg-server.nix) recursively chowns the
  whole backup tree.

Restore them into `/mnt/persistent/` before `nixos-install`, then bind the new
container with `rebind-clevis-fleet Ragnarok`. The backup drive is untouched by a
root reinstall.

## Rebuilding

Ragnarok is the `ragnarok` deployment in X-Nix, built on Heimdall and switched by
its own agent; it switches automatically when the flake changes.
