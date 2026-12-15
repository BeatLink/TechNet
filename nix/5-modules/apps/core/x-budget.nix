# X-Budget Desktop ###################################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.core.xBudget;
in
{
    options.technet.apps.core.xBudget.enable = lib.mkEnableOption "X-Budget desktop app";

    config = lib.mkIf cfg.enable {
        # Devices sync with this one over libp2p on 27741, TCP and UDP; mDNS (5353) lets local devices find it.
        networking.firewall.allowedTCPPorts = [ 27741 ];
        networking.firewall.allowedUDPPorts = [ 27741 5353 ];

        home-manager.users.beatlink.home = {
            packages = [ inputs.x-budget.packages.${pkgs.stdenv.hostPlatform.system}.desktop ];
            persistence."/Storage/Apps/Core/X-Budget".directories = [ ".config/x-budget" ];
        };
    };
}
