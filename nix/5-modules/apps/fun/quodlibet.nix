# Quod Libet #########################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.fun.quodlibet;
in
{
    options.technet.apps.fun.quodlibet.enable = lib.mkEnableOption "Quod Libet music player";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink =
            { config, ... }:
            {
                home = {
                    packages = [
                        (pkgs.quodlibet.override {
                            withMusicBrainzNgs = true;
                            withDbusPython = true;
                        })
                    ];
                    persistence."/Storage/Apps/Fun/Quodlibet".directories = [ ".config/quodlibet" ];
                    file.".config/autostart/io.github.quodlibet.QuodLibet.desktop".source =
                        config.lib.file.mkOutOfStoreSymlink "/home/beatlink/.nix-profile/share/applications/io.github.quodlibet.QuodLibet.desktop";
                };
            };
    };
}
