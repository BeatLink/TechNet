# Baobab #############################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.system.baobab;
in
{
    options.technet.apps.system.baobab.enable = lib.mkEnableOption "Baobab disk usage analyzer";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home = {
            packages = [ pkgs.baobab ];
            persistence."/Storage/Apps/System/Baobab" = { };
        };
    };
}
