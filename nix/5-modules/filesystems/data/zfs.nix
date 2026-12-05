# Data Backend: ZFS ##################################################################################################################################
#
# /Storage from the data-pool-<host>/storage ZFS dataset.
#

{ config, lib, ... }:
{
    config = lib.mkIf (config.technet.filesystems.data.backend == "zfs") {
        fileSystems."/Storage" = {
            device = "data-pool-${config.networking.hostName}/storage"; # Created by hand at install, not by disko
            fsType = "zfs";
            options = [
                "zfsutil"
                "nofail" # nofail keeps a missing pool from stranding the boot
            ];
            neededForBoot = true; # Must stay true: clevis unlocks the dataset only in the initrd, so a stage 2 mount finds no key
        };
    };
}
