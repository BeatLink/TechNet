# Data Pool ##########################################################################################################################################
#
# /Storage from the fleet's ZFS data pool. Independent of the root backend, because the two drives are independent: a host can move its root off
# ZFS and keep the pool, or the reverse. A host without it describes its own /Storage in its data-drive.nix.
#

{ config, lib, ... }:
let
    dataPool = "data-pool-${config.networking.hostName}";
in
{
    options.technet.filesystems.dataPool.enable =
        lib.mkEnableOption "/Storage as the fleet's data-pool-<host>/storage ZFS dataset";

    config = lib.mkIf config.technet.filesystems.dataPool.enable {
        fileSystems."/Storage" = {
            device = "${dataPool}/storage"; # Created by hand at install, not by disko
            fsType = "zfs";
            options = [
                "zfsutil"
                "nofail" # nofail keeps a missing pool from stranding the boot
            ];
            neededForBoot = true; # Must stay true: clevis unlocks the dataset only in the initrd, so a stage 2 mount finds no key and fails to decrypt
        };
    };
}
