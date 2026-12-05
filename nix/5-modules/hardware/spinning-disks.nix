# Spinning Disks #####################################################################################################################################
#
# Policies for rotational disks, matched by udev on queue/rotational so SSDs keep their defaults.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.hardware.spinningDisks;
    smartctl = lib.getExe' pkgs.smartmontools "smartctl";
in
{
    options.technet.hardware.spinningDisks = {
        bfq.enable = lib.mkEnableOption "the BFQ scheduler, the one that honours cgroup IOWeight, so a low-weight slice yields the disk";

        writeCacheOff.enable = lib.mkEnableOption "turning the write cache off, so a power cut cannot drop writes the disk has acknowledged";
    };

    config = lib.mkMerge [
        (lib.mkIf cfg.bfq.enable {
            boot.kernelModules = [ "bfq" ];
            services.udev.extraRules = ''
                ACTION=="add|change", KERNEL=="sd[a-z]", ATTR{queue/rotational}=="1", ATTR{queue/scheduler}="bfq"
            '';
        })

        (lib.mkIf cfg.writeCacheOff.enable {
            services.udev.extraRules = ''
                ACTION=="add", SUBSYSTEM=="block", KERNEL=="sd[a-z]", ATTR{queue/rotational}=="1", RUN+="${smartctl} -d sat -s wcache,off /dev/%k"
            '';
        })
    ];
}
