# Boot Splash ########################################################################################################################################
#
# The Plymouth splash and the log verbosity behind it. Press Esc during boot to swap the splash for the message log.
#

{ config, lib, ... }:
{
    options.technet.boot.splash.enable =
        lib.mkEnableOption "the Plymouth boot splash and a quiet console behind it";

    config = lib.mkMerge [
        { x-plymouth.enable = config.technet.boot.splash.enable; }

        (lib.mkIf config.technet.boot.splash.enable {
            # The console carries errors only so the splash stays clean, while udev keeps logging at info: the kernel ring buffer takes every
            # message regardless of console level, so journald still holds a full boot to read back afterwards.
            boot.consoleLogLevel = 3; # Not lower: a silent console hides the panic that boot.shell_on_fail exists to catch
            boot.kernelParams = [
                "systemd.show_status=false"
                "rd.systemd.show_status=false"
                "udev.log_level=info"
                "rd.udev.log_level=info"
            ];
            services.journald.settings.Journal.RateLimitBurst = 0; # Journald drops the bulk of this verbosity at the default burst of 10000
        })
    ];
}
