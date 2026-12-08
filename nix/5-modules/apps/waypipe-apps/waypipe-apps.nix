# Waypipe Client Apps ################################################################################################################################
#
# Parameterized desktop launchers that run GUI applications on a remote TechNet waypipe server (default: Heimdall) and display them locally.
#

{ config, lib, ... }:
{
    options.technet.apps.waypipeApps = {
        enable = lib.mkEnableOption "desktop applications launched over waypipe from a remote TechNet server";

        server = lib.mkOption {
            type = lib.types.str;
            default = "heimdall";
            description = "Lowercase TechNet hostname of the waypipe server hosting the applications.";
        };

        profile = lib.mkOption {
            type = lib.types.str;
            default = config.networking.hostName;
            description = "Per-client profile directory name under /Storage/PhoneApps/<App>/<profile>.";
        };
    };
}
