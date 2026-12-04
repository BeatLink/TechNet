# Swap File ##########################################################################################################################################
#
# A swapfile on its own btrfs subvolume. Applies only on the btrfs-luks storage backend, whose disko layout holds the subvolumes.
#

{ config, lib, ... }:
let
    cfg = config.technet.filesystems.swap;
in
{
    options.technet.filesystems.swap = {
        enable = lib.mkEnableOption "a swapfile on its own btrfs subvolume";

        size = lib.mkOption {
            type = lib.types.str;
            default = "8G";
            description = "Size of the swapfile, in disko's size notation.";
        };
    };

    # A subvolume of its own, because @root is rolled back every boot and btrfs will not snapshot a subvolume holding an active swapfile
    config = lib.mkIf (cfg.enable && config.technet.storage.backend == "btrfs-luks") {
        disko.devices.disk.root-drive.content.partitions.cryptroot.content.content.subvolumes."@swap" = {
            mountpoint = "/swap";
            mountOptions = [ "noatime" ];
            swap.swapfile.size = cfg.size;
        };
    };
}
