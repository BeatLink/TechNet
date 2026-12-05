# Swap ###############################################################################################################################################
#
# Compressed swap. Zram is a fixed-size compressed block device that is itself the swap. Zswap is a compressed cache ahead of a real swap device, so
# hot pages keep RAM and the shrinker writes the coldest out to disk; it needs that device, either the @swap swapfile here or a partition the host's
# layout declares.
#

{ config, lib, ... }:
let
    cfg = config.technet.filesystems.swap;
in
{
    options.technet.filesystems.swap = {
        type = lib.mkOption {
            type = lib.types.enum [
                "none"
                "zram"
                "zswap"
            ];
            default = "none";
            description = "Which compressed swap the host runs.";
        };

        swapfile = {
            enable = lib.mkEnableOption "a swapfile on its own btrfs subvolume, the backing device for zswap on the btrfs-luks backend";

            size = lib.mkOption {
                type = lib.types.str;
                default = "8G";
                description = "Size of the swapfile, in disko's size notation.";
            };
        };
    };

    config = lib.mkMerge [

        # Zram #######################################################################################################################################
        (lib.mkIf (cfg.type == "zram") {
            zramSwap.enable = true;
        })

        # Zswap ######################################################################################################################################
        (lib.mkIf (cfg.type == "zswap") {
            boot.kernelParams = [
                "zswap.enabled=1"
                "zswap.compressor=zstd" # Built in, and it compresses better than lz4, which is a module that trades ratio for CPU
                "zswap.max_pool_percent=25" # A quarter of RAM at most for compressed pages, so the cache cannot become the largest consumer of memory itself
                "zswap.shrinker_enabled=1" # Proactive writeback of the coldest pages to the device, rather than only once the pool is full
            ];
            boot.kernel.sysctl = {
                "vm.swappiness" = 100;
                "vm.watermark_scale_factor" = 200;
            };
        })

        # Paging Behaviour ###########################################################################################################################
        (lib.mkIf (cfg.type != "none") {
            boot.kernel.sysctl."vm.page-cluster" = 0; # Readahead amortises a seek that a compressed pool does not have, so the extra pages are decompression for nothing
        })

        # Swapfile ###################################################################################################################################
        # A subvolume of its own, because @root is rolled back every boot and btrfs will not snapshot a subvolume holding an active swapfile
        (lib.mkIf (cfg.swapfile.enable && config.technet.filesystems.root.backend == "btrfs-luks") {
            disko.devices.disk.root-drive.content.partitions.cryptroot.content.content.subvolumes."@swap" = {
                mountpoint = "/swap";
                mountOptions = [ "noatime" ];
                swap.swapfile.size = cfg.swapfile.size;
            };
        })
    ];
}
