# X-Movies Desktop ###################################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.core.xMovies;
in
{
    options.technet.apps.core.xMovies.enable = lib.mkEnableOption "X-Movies desktop app";

    config = lib.mkIf cfg.enable {
        networking.firewall.allowedTCPPorts = [ 27751 ];
        networking.firewall.allowedUDPPorts = [ 27751 5353 ];

        home-manager.users.beatlink.home = {
            packages = [ inputs.x-movies.packages.${pkgs.stdenv.hostPlatform.system}.desktop ];
            persistence."/Storage/Apps/Core/X-Movies".directories = [ ".config/x-movies" ];
        };
    };
}
