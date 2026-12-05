# Watchdog ###########################################################################################################################################
#
# Reboots a host whose userspace stops answering: systemd feeds softdog every 30 seconds, and softdog resets the machine when the feeding stops.
#

{ config, lib, ... }:
let
    cfg = config.technet.system.watchdog;
in
{
    options.technet.system.watchdog = {
        enable = lib.mkEnableOption "softdog fed by systemd's runtime watchdog";

        panic = lib.mkEnableOption "panicking instead of resetting quietly, so the stuck task's stack is saved for the next boot to log";
    };

    config = lib.mkIf cfg.enable {
        boot.initrd.kernelModules = [ "softdog" ];
        boot.kernelParams = [ "softdog.soft_margin=30" ] ++ lib.optional cfg.panic "softdog.soft_panic=1";
        systemd.settings.Manager = {
            RuntimeWatchdogSec = "30s";
            WatchdogDevice = "/dev/watchdog0"; # softdog, which takes the first number by loading from the initrd, ahead of any hardware timer
        };
    };
}
