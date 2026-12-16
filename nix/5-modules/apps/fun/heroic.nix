# Heroic #############################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.fun.heroic;
in
{
    options.technet.apps.fun.heroic.enable = lib.mkEnableOption "Heroic Games Launcher";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home = {
            packages = [ pkgs.heroic ];
            persistence."/Storage/Apps/Fun/Heroic".directories = [
                ".config/heroic"
                ".local/share/heroic/games" # Hidden, so the bind mount stays out of Nemo's sidebar
            ];
        };
    };
}
