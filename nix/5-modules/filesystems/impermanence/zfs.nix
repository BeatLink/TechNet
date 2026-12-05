# Impermanence #######################################################################################################################################
#
# Rolls the root and home datasets back to their blank snapshots in the initrd, so only persistence.nix and home.persistence entries survive a boot.
#
# Runs with technet.filesystems.impermanence on a root.backend = "zfs" host. The btrfs-luks equivalent lives in btrfs-luks.nix beside it.
#

{
    pkgs,
    config,
    lib,
    ...
}:
{
    config =
        lib.mkIf
            (config.technet.filesystems.impermanence.enable && config.technet.filesystems.root.backend == "zfs")
            {
                boot.initrd.systemd.services.rollback = {
                    description = "Rollback ZFS root subvolume to a pristine state";
                    wantedBy = [ "initrd.target" ];
                    after = [ "zfs-import-root-pool-${config.networking.hostName}.service" ];
                    before = [ "sysroot.mount" ];
                    path = with pkgs; [ zfs ];
                    unitConfig.DefaultDependencies = "no";
                    serviceConfig.Type = "oneshot";
                    script = ''
                        zfs rollback -Rf root-pool-${config.networking.hostName}/root@blank &&
                        zfs rollback -Rf root-pool-${config.networking.hostName}/root/home@blank &&
                        echo "Rollback Complete"
                    '';
                };
            };
}
