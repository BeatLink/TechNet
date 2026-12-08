# ZFS ################################################################################################################################################
#
# ZFS support in the kernel and initrd, plus the trim and scrub timers that keep the pools healthy.
#

{ config, lib, ... }:
let
    cfg = config.technet.filesystems.zfs;
    rootPool = "root-pool-${config.networking.hostName}";
    dataPool = "data-pool-${config.networking.hostName}";
    usesZfs =
        config.technet.filesystems.root.backend == "zfs"
        || config.technet.filesystems.data.backend == "zfs";
in
{
    options.technet.filesystems.zfs = {
        shingledDisks.enable = lib.mkEnableOption "deep ZFS vdev queues so spinning shingled drives can elevator-sort writes";

        arcMax = lib.mkOption {
            type = lib.types.nullOr lib.types.int;
            default = null;
            description = "Optional zfs_arc_max cap in bytes.";
        };

        arcDnodeLimit = lib.mkOption {
            type = lib.types.nullOr lib.types.int;
            default = null;
            description = "Optional zfs_arc_dnode_limit in bytes.";
        };
    };

    # Only on a host with a ZFS root or data pool, since loading the module and running its timers elsewhere costs memory and battery for nothing
    config = lib.mkIf usesZfs (
        lib.mkMerge [

            # ZFS Support ############################################################################################################################
            {
                boot = {
                    supportedFilesystems = [ "zfs" ];
                    initrd = {
                        supportedFilesystems = [ "zfs" ];
                        # The data pool must import after root, otherwise the two race; a btrfs-luks host has no root pool to order against
                        systemd.services = lib.mkIf (config.technet.filesystems.root.backend == "zfs") {
                            "zfs-import-${dataPool}".after = [ "zfs-import-${rootPool}.service" ];
                        };
                    };
                    zfs.forceImportRoot = false;
                };
            }

            # Filesystem Maintenance #################################################################################################################
            {
                services = {
                    zfs = {
                        autoScrub.enable = true;

                        # Off: borg, Syncthing and this flake already cover backups, and snapshots only pin freed blocks on pools that run near full
                        autoSnapshot.enable = false;
                    };
                };
            }

            # ARC Cap ################################################################################################################################
            (lib.mkIf (cfg.arcMax != null || cfg.arcDnodeLimit != null) {
                boot.extraModprobeConfig = ''
                    options zfs ${
                        lib.concatStringsSep " " (
                            lib.optional (cfg.arcMax != null) "zfs_arc_max=${toString cfg.arcMax}"
                            ++ lib.optional (cfg.arcDnodeLimit != null) "zfs_arc_dnode_limit=${toString cfg.arcDnodeLimit}"
                        )
                    }
                '';
            })

            # Shingled Disks #########################################################################################################################
            (lib.mkIf cfg.shingledDisks.enable {
                # Deep queues let the disks sort requests by head position, which is the only thing that makes the shingled drive keep up
                boot.extraModprobeConfig = ''
                    options zfs zfs_vdev_max_active=32
                    options zfs zfs_vdev_async_write_min_active=12
                    options zfs zfs_vdev_async_write_max_active=24
                    options zfs zfs_vdev_async_read_max_active=8
                    options zfs zfs_vdev_sync_read_min_active=10
                    options zfs zfs_vdev_sync_read_max_active=16
                    options zfs zfs_vdev_scrub_min_active=8
                    options zfs zfs_vdev_scrub_max_active=24
                    options zfs zfs_resilver_min_time_ms=6000
                '';
            })
        ]
    );
}
