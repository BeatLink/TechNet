# Root Drive Disko (btrfs on LUKS) ###################################################################################################################
#
# The same roles as the ZFS layout -- an EFI partition, then root, nix, persistent and home -- as btrfs subvolumes inside one LUKS container.
#
# Selected by technet.filesystems.root.backend = "btrfs-luks". LUKS2 defaults to aes-xts-plain64, which dm-crypt runs through the kernel crypto API and so
# through the CPU's aes/pmull instructions; that is the entire reason this layout exists. See ../root.nix for the measurements.
#
{ config, lib, ... }:
let
    cfg = config.technet.filesystems.root;

    # The LUKS container and its btrfs subvolumes, the same whichever partitions they sit on
    cryptroot = {
        type = "luks";
        name = "cryptroot"; # Names /dev/mapper/cryptroot, which the rollback service and technet.security.clevis.luksDevices both spell out
        passwordFile = "/tmp/encryption.key"; # Written by the installer; disko feeds it through $(cat), which strips the trailing newline the same way rebind-clevis does
        settings = {
            allowDiscards = true; # Lets fstrim reach the eMMC through dm-crypt, at the cost of revealing which blocks are unused
        };

        content = {
            type = "btrfs";
            extraArgs = [ "-f" ];

            subvolumes = {
                "@root" = {
                    mountpoint = "/";
                    mountOptions = [
                        "compress=zstd"
                        "noatime"
                        "discard=async"
                    ];
                };
                "@nix" = {
                    mountpoint = "/nix";
                    mountOptions = [
                        "compress=zstd"
                        "noatime"
                        "discard=async"
                    ];
                };
                "@persistent" = {
                    mountpoint = "/persistent";
                    mountOptions = [
                        "compress=zstd"
                        "noatime"
                        "discard=async"
                    ];
                };
                "@home" = {
                    mountpoint = "/home";
                    mountOptions = [
                        "compress=zstd"
                        "noatime"
                        "discard=async"
                    ];
                };
            };

            # Impermanence snapshots @root and @home back from these every boot; removing them strands the rollback
            postCreateHook = ''
                MNTPOINT=$(mktemp -d)
                mount /dev/mapper/cryptroot "$MNTPOINT" -o subvol=/
                trap 'umount "$MNTPOINT"; rm -rf "$MNTPOINT"' EXIT
                btrfs subvolume snapshot -r "$MNTPOINT/@root" "$MNTPOINT/@root-blank"
                btrfs subvolume snapshot -r "$MNTPOINT/@home" "$MNTPOINT/@home-blank"
            '';
        };
    };
in
{
    options.technet.filesystems.root.existingPartitions = lib.mkOption {
        type = lib.types.nullOr (
            lib.types.submodule {
                options = {
                    boot = lib.mkOption {
                        type = lib.types.str;
                        description = "Partition formatted as the ext4 /boot.";
                    };
                    root = lib.mkOption {
                        type = lib.types.str;
                        description = "Partition holding the LUKS container.";
                    };
                };
            }
        );
        default = null;
        description = ''
            Two partitions that already exist, in place of a GPT written over the
            whole of root-drive: an ext4 /boot and the LUKS container. For a disk
            whose partition table must stay, such as the Glass's, where the
            bootloader lives in partitions of the same eMMC.
        '';
    };

    # mkIf, not if/else: the module system must see what this defines without reading its own option
    config = lib.mkIf (cfg.backend == "btrfs-luks") (
        lib.mkMerge [
            (lib.mkIf (cfg.existingPartitions == null) {
                disko.devices.disk.root-drive = {
                    type = "disk";
                    content = {
                        type = "gpt";
                        partitions = {

                            # EFI ----------------------------------------------------------------------------------------------------------------------------
                            efi = {
                                size = "512M";
                                type = "EF00";
                                content = {
                                    type = "filesystem";
                                    format = "vfat";
                                    mountpoint = "/boot";
                                    mountOptions = [ "umask=0077" ]; # Adds security, prevent world readable boot
                                };
                            };

                            # Encrypted Root -------------------------------------------------------------------------------------------------------------
                            cryptroot = {
                                size = "100%";
                                content = cryptroot;
                            };
                        };
                    };
                };
            })
            (lib.mkIf (cfg.existingPartitions != null) {
                disko.devices.disk = {
                    boot-drive = {
                        type = "disk";
                        device = cfg.existingPartitions.boot;
                        content = {
                            type = "filesystem";
                            format = "ext4";
                            mountpoint = "/boot";
                        };
                    };
                    root-drive = {
                        type = "disk";
                        device = cfg.existingPartitions.root;
                        content = cryptroot;
                    };
                };
            })
        ]
    );
}
