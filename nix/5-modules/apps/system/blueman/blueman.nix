# Blueman ############################################################################################################################################

{ config, lib, ... }:
let
    cfg = config.technet.apps.system.blueman;
in
{
    options.technet.apps.system.blueman.enable = lib.mkEnableOption "Blueman Bluetooth manager";

    config = lib.mkIf cfg.enable {
        services.blueman.enable = true;
        technet.desktop.dconf.roots = [ ./dconf ];
    };
}
