# Watchdog ###########################################################################################################################################
#
# Reboots a host whose userspace stops answering: systemd feeds softdog every 30 seconds, and softdog resets the machine when the feeding stops.
# Softdog needs a kernel that still runs its timers, so a chipset timer can stand behind it for a freeze that stops those too.
#

{
    config,
    lib,
    ...
}:
let
    cfg = config.technet.system.watchdog;
in
{
    options.technet.system.watchdog = {
        enable = lib.mkEnableOption "softdog fed by systemd's runtime watchdog";

        panic = lib.mkEnableOption "panicking instead of resetting quietly, so the stuck task's stack is saved for the next boot to log";

        hardwareDriver = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            example = "intel_oc_wdt";
            description = ''
                Driver of the chipset timer that resets the machine when the kernel itself is stuck, or null for softdog alone. Its name must
                also be the timer's `identity` in /sys/class/watchdog. Prove that it resets the machine first: some load and never count down.
            '';
        };
    };

    config = lib.mkIf cfg.enable (
        lib.mkMerge [
            {
                boot.initrd.kernelModules = [ "softdog" ];
                boot.kernelParams = [ "softdog.soft_margin=30" ] ++ lib.optional cfg.panic "softdog.soft_panic=1";
                systemd.settings.Manager = {
                    RuntimeWatchdogSec = "30s";
                    WatchdogDevice = "/dev/watchdog0"; # softdog, which takes the first number by loading from the initrd, ahead of any hardware timer
                };
            }

            (lib.mkIf (cfg.hardwareDriver != null) {
                boot.kernelModules = [ cfg.hardwareDriver ];
                # Well past softdog's 30 s, so its panic can save the stack and restart the machine first
                boot.extraModprobeConfig = "options ${cfg.hardwareDriver} heartbeat=120";

                systemd.services.hardware-watchdog = {
                    description = "Feed the chipset's watchdog timer";
                    wantedBy = [ "multi-user.target" ];
                    after = [ "systemd-modules-load.service" ];
                    unitConfig.StartLimitIntervalSec = 0;
                    serviceConfig = {
                        Restart = "always";
                        RestartSec = 5;
                        OOMScoreAdjust = -1000;
                    };
                    # Systemd feeds only one device, and that is softdog. Writing V before closing stops the timer; any other exit leaves it running.
                    script = ''
                        for timer in /sys/class/watchdog/watchdog*; do
                            if [ "$(cat "$timer/identity")" = ${lib.escapeShellArg cfg.hardwareDriver} ]; then
                                exec 3> "/dev/$(basename "$timer")"
                                trap 'printf V >&3; exit 0' TERM
                                while true; do
                                    printf . >&3
                                    sleep 10 3>&- &
                                    wait $!
                                done
                            fi
                        done
                        echo "no ${cfg.hardwareDriver} timer found" >&2
                        exit 1
                    '';
                };
            })
        ]
    );
}
