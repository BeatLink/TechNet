# Data Backend #######################################################################################################################################
#
# Which drive holds /Storage. Independent of the root backend, because the two drives are independent: a host can move its root off ZFS and keep
# the pool, or the reverse.
#

{ lib, ... }:
{
    options.technet.filesystems.data = {
        backend = lib.mkOption {
            type = lib.types.nullOr (
                lib.types.enum [
                    "zfs"
                    "btrfs-luks"
                ]
            );
            default = null;
            description = ''
                Drive behind /Storage, or null for a host that keeps /Storage on
                its root drive.

                `zfs`: the data-pool-<host>/storage dataset, created by hand at
                install and unlocked by clevis loading its key.

                `btrfs-luks`: one @storage btrfs subvolume inside a LUKS
                container on `device`, opened as cryptstorage.
            '';
        };

        device = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "The btrfs-luks backend's LUKS partition, by a stable /dev/disk path.";
        };

        discard = lib.mkEnableOption "passing discards through LUKS and btrfs, for flash storage";

        deviceTimeout = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            example = "90s";
            description = "How long the btrfs-luks mount waits for its device, which includes the clevis unlock; null keeps systemd's default.";
        };
    };
}
