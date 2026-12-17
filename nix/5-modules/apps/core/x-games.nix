# X-Games Desktop ####################################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.core.xGames;
in
{
    options.technet.apps.core.xGames.enable = lib.mkEnableOption "X-Games desktop app";

    config = lib.mkIf cfg.enable {
        networking.firewall.allowedTCPPorts = [ 27821 ];
        networking.firewall.allowedUDPPorts = [ 27821 5353 ];

        home-manager.users.beatlink.home = {
            packages = [ inputs.x-games.packages.${pkgs.stdenv.hostPlatform.system}.desktop ];
            persistence."/Storage/Apps/Core/X-Games".directories = [ ".config/x-games" ];
        };
    };
}
