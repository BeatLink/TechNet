# X-Stream Desktop ###################################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.core.xStream;
in
{
    options.technet.apps.core.xStream.enable = lib.mkEnableOption "X-Stream desktop app";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home = {
            packages = [ inputs.x-stream.packages.${pkgs.stdenv.hostPlatform.system}.desktop ];
            persistence."/Storage/Apps/Core/X-Stream".directories = [ ".config/x-stream" ];
        };
    };
}
