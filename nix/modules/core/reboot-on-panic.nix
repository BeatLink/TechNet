# Reboot On Panic ####################################################################################################################################
#
# Panic reboots ten seconds later, and the kernelParam covers panics that hit before sysctls are applied.
#

{ config, lib, ... }:
{
    options.technet.core.rebootOnPanic.enable =
        lib.mkEnableOption "rebooting ten seconds after a kernel panic";

    config = lib.mkIf config.technet.core.rebootOnPanic.enable {
        boot = {
            kernelParams = [ "panic=10" ];
            kernel.sysctl = {
                "kernel.panic" = 10;
            };
        };
    };
}
