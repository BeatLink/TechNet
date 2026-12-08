# File Roller ########################################################################################################################################

{ config, lib, ... }:
let
    cfg = config.technet.apps.tools.fileroller;
in
{
    options.technet.apps.tools.fileroller.enable = lib.mkEnableOption "File Roller dconf settings";

    config = lib.mkIf cfg.enable {
        technet.desktop.dconf.roots = [ ./dconf ];
    };
}
