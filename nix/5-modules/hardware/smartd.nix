# SMART Monitoring ###################################################################################################################################
#
# Runs smartd on every SMART-capable drive, with a short self-test nightly and a long one weekly, because a drive's own verdict stays PASSED through
# thousands of reallocated sectors while an extended test names the sector it could not read.
#

{ config, lib, ... }:
{
    options.technet.hardware.smartd.enable =
        lib.mkEnableOption "smartd with nightly short and weekly long self-tests";

    config = lib.mkIf config.technet.hardware.smartd.enable {
        services.smartd = {
            enable = true;

            # Temperatures suit flash, which is all the fleet runs bar one spinning disk that sets its own lower ceiling; a 0 difference drops change logging.
            defaults.monitored = "-a -S on -n standby,q -s (S/../.././02|L/../../6/03) -W 0,70,78";
        };
    };
}
