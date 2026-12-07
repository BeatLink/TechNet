# hddtemp ############################################################################################################################################
#
# SATA drive temperature daemon for drives that do not expose hwmon temperatures on their own.
#

{ config, lib, ... }:
let
    cfg = config.technet.hardware.hddtemp;
in
{
    options.technet.hardware.hddtemp = {
        enable = lib.mkEnableOption "the hddtemp SATA drive temperature daemon";

        drives = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "Device paths of SATA drives to monitor.";
        };

        dbEntries = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "Extra hddtemp database entries for drives missing from upstream hddtemp.db.";
        };
    };

    config = lib.mkIf cfg.enable {
        hardware.sensor.hddtemp = {
            enable = true;
            inherit (cfg) drives dbEntries;
        };

        # nixpkgs writes one `echo >> $file` per dbEntry, which trips SC2129, yet its own module also turns the strict check on
        systemd.services.hddtemp.enableStrictShellChecks = lib.mkForce false;
    };
}
