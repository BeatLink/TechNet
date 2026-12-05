# Root Backend #######################################################################################################################################
#
# Which root-drive implementation a host uses. The layout, the boot-time wipe and the unlock all have to agree with each other, so every
# backend-specific file reads this one option rather than being switched independently and drifting apart.
#

{ config, lib, ... }:
{
    options.technet.filesystems.root.backend = lib.mkOption {
        type = lib.types.nullOr (
            lib.types.enum [
                "zfs"
                "btrfs-luks"
            ]
        );
        default = null;
        description = ''
            Root drive implementation for this host, or null for a host that
            describes its own root.

            `zfs`: one pool per host with ZFS native aes-256-gcm, unlocked by
            clevis loading the dataset key.

            `btrfs-luks` puts btrfs subvolumes inside a LUKS container instead.
            It exists because OpenZFS carries its own crypto and never calls the
            kernel crypto API, so on aarch64 its AES-GCM runs as generic C while
            the CPU's own aes/pmull instructions sit unused. dm-crypt is GPL
            kernel code and does reach them. Measured on Thor, MB/s write/read:
            ZFS gcm 21.8/23.8, ZFS ccm 29.6/34.2, LUKS aes-xts + btrfs 91.4/195.9.

            Only worth choosing on a host whose CPU lacks accelerated ZFS crypto;
            x86 hosts have AES-NI and PCLMULQDQ and are faster on ZFS as they are.
        '';
    };

    # Mounted in the initrd, before the impermanence rollback and the persistence bind mounts run
    config = lib.mkIf (config.technet.filesystems.root.backend != null) {
        fileSystems = {
            "/".neededForBoot = true;
            "/boot".neededForBoot = true;
            "/nix".neededForBoot = true;
            "/persistent".neededForBoot = true;
            "/home".neededForBoot = true;
        };
    };
}
