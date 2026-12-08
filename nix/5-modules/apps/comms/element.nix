# Element ############################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.comms.element;
in
{
    options.technet.apps.comms.element.enable = lib.mkEnableOption "Element Matrix desktop client";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home = {
            packages = [ pkgs.element-desktop ];
            persistence."/Storage/Apps/Comms/Element".directories = [ ".config/Element" ];
        };
    };
}
