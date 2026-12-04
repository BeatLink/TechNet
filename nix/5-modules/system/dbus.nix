# D-Bus ##############################################################################################################################################
#
# Reserves memory and CPU for the system bus, which turns an accepted SSH connection into a session, so a host under pressure can still be reached.
#

{ config, lib, ... }:
{
    options.technet.system.dbus.enable =
        lib.mkEnableOption "the system bus's memory and CPU reservation";

    config = lib.mkIf config.technet.system.dbus.enable {
        systemd.services.dbus.serviceConfig = {
            MemoryMin = "16M";
            CPUWeight = 500;
            OOMScoreAdjust = -900;
        };
    };
}
