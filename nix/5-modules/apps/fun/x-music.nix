# X-Music Desktop ####################################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.fun.xMusic;
in
{
    options.technet.apps.fun.xMusic.enable = lib.mkEnableOption "X-Music desktop player";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home = {
            packages = [ inputs.x-music.packages.${pkgs.stdenv.hostPlatform.system}.desktop ];
            persistence."/Storage/Apps/Fun/X-Music".directories = [ ".config/x-music" ];
        };
    };
}
