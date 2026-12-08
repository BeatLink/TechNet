# Play it Slowly #####################################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.fun.playitslowly;
in
{
    options.technet.apps.fun.playitslowly.enable =
        lib.mkEnableOption "Play it Slowly music practice player";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home = {
            packages = [ inputs.playitslowly.packages.${pkgs.stdenv.hostPlatform.system}.default ];
            persistence."/Storage/Apps/Fun/PlayItSlowly".files = [ ".config/playitslowly.json" ];
        };
    };
}
