# Lid-Closed Server ##################################################################################################################################
#
# A laptop run as a server with its lid shut: closing the lid never suspends it, and the built-in panel turns off after a minute.
#

{ config, lib, ... }:
{
    options.technet.hardware.lidClosedServer.enable =
        lib.mkEnableOption "ignoring the lid switch and blanking the console after a minute";

    config = lib.mkIf config.technet.hardware.lidClosedServer.enable {
        services.logind.settings.Login = {
            HandleLidSwitch = "ignore";
            HandleLidSwitchExternalPower = "ignore";
            HandleLidSwitchDocked = "ignore";
        };

        boot.kernelParams = [ "consoleblank=60" ];
    };
}
