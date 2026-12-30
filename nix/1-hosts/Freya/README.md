# Freya

Google Glass XE-C (OMAP4430, armv7l, 1 GiB RAM), running the glass-xe-nixos hardware layer. Heimdall cross-builds
it (buildPlatform x86_64) on glass-xe-nixos's nixpkgs pin (`nixpkgs.nix`), substituting that repo's armv7l cache.

## Stage A (before the install)

Freya runs on the Glass's existing storage and boot chain: the system lives unencrypted in `/data/nixos` on the
userdata partition, and the busybox stage 1 inside the flashed boot.img (boot partition p7) finds
`/data/nixos/system`. On top of that come only a hand-picked set of flags: WireGuard (10.100.100.7), sops,
NetworkManager Wi-Fi, users and ssh, and the X-Nix, X-Backups and X-Monitor agents. glass-showcase stays as the
display UI.

## Stage B (current config): kexec loader + LUKS btrfs

The boot and recovery partitions are 8 MiB each. A real NixOS initrd with cryptsetup, btrfs and Wi-Fi firmware
doesn't fit there beside the kernel, and the bootloader loads an external ramdisk at 0x81000000, which a large
decompressed kernel overlaps. So:

- **Boot chain.** boot.img becomes a small loader. Its stage 1 picks a generation from an unencrypted `/boot`
  partition and kexecs that generation's modular kernel and NixOS initrd. kexec works on omap2plus (CONFIG_KEXEC=y);
  it still needs a RAM-only test on the Glass.
- **Storage.** Userdata (p10) is reformatted anyway, so this is the moment to split it into an ext4 `/boot` and a
  LUKS2 btrfs root (impermanence like the other hosts).
- **Unlock.** clevis + tang over Wi-Fi in the initrd, as on Thor and using Thor's tang servers. The fallback is a
  passphrase over initrd SSH, on the USB gadget network (and Wi-Fi). Consequences:
  - The initrd needs brcmfmac, wpa_supplicant with the Wi-Fi credentials, clevis, the USB gadget (NCM/RNDIS) and sshd.
  - The BCM4330 firmware, NVRAM and Bluetooth patch RAM must sit on `/boot`, because `/var/lib/glass-firmware` is on
    the root that gets encrypted.
  - New secrets in `secrets/admin/nixtool.yaml`: `freya_ssh_initrd_key` (with `technet.host.ssh.initrdHostKey` in
    `identity.nix`) and `freya_encryption_key` (the LUKS passphrase, for the installer and rebinding clevis).

Set by `technet.platforms.devices.glassXe.encryptedRoot`: `glass.boot.loader = "kexec"`, `glass.initrd.wifi` with the home network's
PSK (a sops template appended to the initrd, so unencrypted on `/boot`), `filesystems.root.backend = "btrfs-luks"` on
`existingPartitions` (partlabels `nixos-boot` and `nixos-root`, never a GPT over the whole eMMC), impermanence and clevis.
`/var/lib/glass-firmware` is persisted: the stock system partition it was copied from is gone.

## Display: X-DE

X-DE's session (`services.x-de`, device `glass`) owns the display on tty1: WPE-Node draws straight to it through WPE's
DRM backend, one fullscreen app at a time. Heimdall substitutes `x-de-armv7l`, WPE-Node's armv7l WebKit and X-Pad from
their release caches (`xDeCache`, `wpeNodeCache`, `xAppsCache`), and Freya fetches the finished system from Heimdall's
Attic cache. glass-showcase is still installed but not started;
`systemctl start glass-showcase` takes the display back. The session uses the SGX Mesa's libgbm (`LD_LIBRARY_PATH`), whose
dma-buf import and fences come from the Glass flake, and starts with the display unblanked: WPE's page flips fail while it is
powered off. glass-display still blanks it when idle or taken off; backlight-only blanking while X-DE holds the display is open.

### Apps

X-DE's shell is a slideshow with a slide for each app in `services.x-de.apps`: a tap opens the app, and the camera button
returns to the slideshow. The session's user is in the `input` group, which may read that button.

The one app is X-Pad, from its flake's `x-de` package, which is the same for every processor. It keeps its own copy of
the pad in `~/.config/x-pad`, persisted under `/persistent`, and syncs it with Heimdall's X-Pad over X-App's own encrypted
connection between devices (TCP 27831), not over HTTPS: directly on the home network, or through WireGuard. WebKit's
storage for X-Pad and X-DE's own settings are persisted the same way.

Syncing starts only once the two are linked by hand, with a code accepted on both. Freya's firewall opens neither TCP
27831 nor UDP 5353 (discovery), so Freya finds no devices by itself: Heimdall's X-Pad invites it at its WireGuard
address, 10.100.100.7.

Freya trusts the TechNet root CA (`technet.security.certs`), as the agents and the Attic cache reach Heimdall over HTTPS.
Node reads no system certificates, so X-DE's session names the system's bundle in `NODE_EXTRA_CA_CERTS`.

## Install (stage A -> B)

1. Back up `/data` (the Glass flake's `scripts/repartition.py` does this for its own modes) and `/var/lib/glass-firmware`.
2. Split userdata (p10) into `nixos-boot` (ext4, 512 MiB) and `nixos-root` with the Glass rescue image; partitions 1-9 stay.
3. Run disko for Freya against those partitions with `freya_encryption_key`, install the system built on Heimdall, put the
   firmware under `/persistent/var/lib/glass-firmware` and the host and initrd keys under `/persistent/etc/ssh`.
4. `switch-to-configuration boot` writes the loader entry to `/boot`; flash the Glass flake's boot.img (its stage 1 kexecs it).
5. Bind clevis with `rebind-clevis` once the system is up.
