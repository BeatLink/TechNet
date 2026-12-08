# CKAN ###############################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.fun.ckan;
in
{
    options.technet.apps.fun.ckan.enable = lib.mkEnableOption "CKAN Kerbal Space Program mod manager";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home = {
            packages = [ pkgs.ckan ];
            persistence."/Storage/Apps/Fun/CKAN".directories = [ ".local/share/CKAN" ];
        };
    };
}
