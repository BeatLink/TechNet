# Btrfs ##############################################################################################################################################
#
# The scrub timer a btrfs host gets in place of the ZFS one, so every checksum it holds is still read back on a schedule.
#

{ config, lib, ... }:
let
    fsCfg = config.technet.filesystems;

    # One entry per LUKS container, not per subvolume: a scrub walks the whole device, so / covers @nix and @home
    scrubbed =
        lib.optional (fsCfg.root.backend == "btrfs-luks") "/"
        ++ lib.optional (fsCfg.data.backend == "btrfs-luks") "/Storage";
in
{
    config = lib.mkIf (scrubbed != [ ]) {
        services.btrfs.autoScrub = {
            enable = true;
            fileSystems = scrubbed;
        };

        environment.persistence."/persistent".directories = lib.mkIf fsCfg.impermanence.enable [
            "/var/lib/btrfs"
        ];
    };
}
