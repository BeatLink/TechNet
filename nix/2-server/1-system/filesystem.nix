# Filesystem
#
# Tunes the ZFS queue depths for this host's data pool. The mount itself comes from the shared module in 0-common; the root drive and host ID
# are set in nix/1-hosts/Heimdall.
#

{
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
}
