# Boot Recovery ######################################################################################################################################
#
# Drops to a root shell when stage 1 fails, rather than halting a host that has no other way in.
#

{ config, lib, ... }:
{
    options.technet.core.bootRecovery.enable = lib.mkEnableOption "a recovery shell when stage 1 fails";

    config = lib.mkIf config.technet.core.bootRecovery.enable {
        boot.kernelParams = [ "boot.shell_on_fail" ];
    };
}
