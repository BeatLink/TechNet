# Resource Protection ################################################################################################################################
#
# Reserves memory and CPU along the login path, so a host under enough pressure to stop answering SSH can still be reached instead of power-cycled.
#

{ config, lib, ... }:
{
    options.technet.core.resourceProtection.enable =
        lib.mkEnableOption "memory and CPU reservations along the login path";

    config = lib.mkIf config.technet.core.resourceProtection.enable (
        lib.mkMerge [

            # Reserved Memory ########################################################################################################################
            # memory.min is a reclaim floor, not an allocation: free until the host is short, and a parent must reserve what its children claim
            {
                systemd.slices.system.sliceConfig.MemoryMin = "192M";
                systemd.slices.user.sliceConfig.MemoryMin = "128M";
            }

            # Login Path #############################################################################################################################
            # logind, dbus and sshd (the last two in their own modules) turn a connection into a session; protecting one alone stops at a banner
            {
                systemd.services.systemd-logind.serviceConfig = {
                    MemoryMin = "16M";
                    CPUWeight = 500;
                    OOMScoreAdjust = -900;
                };
            }

        ]
    );
}
