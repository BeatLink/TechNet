# Data Backend: btrfs on LUKS ########################################################################################################################
#
# /Storage as one @storage btrfs subvolume inside the cryptstorage LUKS container, unlocked in the initrd alongside the root.
#

{ config, lib, ... }:
let
    cfg = config.technet.filesystems.data;
in
{
    config = lib.mkIf (cfg.backend == "btrfs-luks") {
        assertions = [
            {
                assertion = cfg.device != null;
                message = "technet.filesystems.data.backend = \"btrfs-luks\" needs technet.filesystems.data.device.";
            }
        ];

        boot.initrd.luks.devices.cryptstorage = {
            inherit (cfg) device;
            allowDiscards = cfg.discard;
            crypttabExtraOpts = [ "nofail" ]; # A missing drive boots without /Storage rather than stalling the initrd
        };

        fileSystems."/Storage" = {
            device = "/dev/mapper/cryptstorage";
            fsType = "btrfs";
            options = [
                "subvol=@storage"
                "compress=zstd"
                "noatime"
            ]
            ++ lib.optional cfg.discard "discard=async"
            ++ [ "nofail" ]
            ++ lib.optional (cfg.deviceTimeout != null) "x-systemd.device-timeout=${cfg.deviceTimeout}";
            neededForBoot = true; # Must stay true: clevis unlocks the device only in the initrd, so a stage 2 mount finds no key
        };
    };
}
