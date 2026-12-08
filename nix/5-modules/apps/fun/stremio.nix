# Stremio ############################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.fun.stremio;
in
{
    options.technet.apps.fun.stremio.enable = lib.mkEnableOption "Stremio desktop media client";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home = {
            packages = [ pkgs.stremio-linux-shell ];
            persistence."/Storage/Apps/Fun/Stremio".directories = [
                ".cache/Smart Code ltd"
                ".config/Smart Code ltd"
                ".local/share/Smart Code ltd"
                ".local/share/stremio"
                ".stremio-server"
            ];
        };
    };
}
