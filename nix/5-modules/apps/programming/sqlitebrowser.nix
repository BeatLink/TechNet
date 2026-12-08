# SQLite Browser #####################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.programming.sqlitebrowser;
in
{
    options.technet.apps.programming.sqlitebrowser.enable = lib.mkEnableOption "DB Browser for SQLite";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home = {
            packages = [ pkgs.sqlitebrowser ];
            persistence."/Storage/Apps/Programming/SQLiteBrowser".directories = [ ".config/sqlitebrowser" ];
        };
    };
}
