# X-Media-Tracker Desktop ############################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.core.xMediaTracker;
in
{
    options.technet.apps.core.xMediaTracker.enable = lib.mkEnableOption "X-Media-Tracker desktop app";

    config = lib.mkIf cfg.enable {
        networking.firewall.allowedTCPPorts = [ 27751 ];
        networking.firewall.allowedUDPPorts = [ 27751 5353 ];

        home-manager.users.beatlink.home = {
            packages = [ inputs.x-media-tracker.packages.${pkgs.stdenv.hostPlatform.system}.desktop ];
            persistence."/Storage/Apps/Core/X-Media-Tracker".directories = [ ".config/x-media-tracker" ];
        };
    };
}
