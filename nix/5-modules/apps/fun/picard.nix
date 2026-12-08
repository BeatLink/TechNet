# MusicBrainz Picard #################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.fun.picard;
in
{
    options.technet.apps.fun.picard.enable = lib.mkEnableOption "MusicBrainz Picard audio tagger";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home = {
            packages = [ pkgs.picard ];
            persistence."/Storage/Apps/Fun/Picard".directories = [
                ".cache/MusicBrainz"
                ".config/MusicBrainz"
            ];
        };
    };
}
