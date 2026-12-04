# Resource Protection ################################################################################################################################
#
# Reserves memory and CPU along the login path, so a host under enough pressure to stop answering SSH can still be reached instead of power-cycled.
#

{ lib, ... }:
{
    config = lib.mkMerge [

        # Reserved Memory ############################################################################################################################
        # memory.min is a reclaim floor rather than an allocation, so it costs nothing until the host is short, and a parent must reserve what its children claim
        {
            systemd.slices.system.sliceConfig.MemoryMin = "192M";
            systemd.slices.user.sliceConfig.MemoryMin = "128M";
        }

        # Login Path #################################################################################################################################
        # logind, dbus and sshd (the last two in their own modules) turn an accepted connection into a session; protecting one alone stops at a banner
        {
            systemd.services.systemd-logind.serviceConfig = {
                MemoryMin = "16M";
                CPUWeight = 500;
                OOMScoreAdjust = -900;
            };
        }

    ];
}
