# X-Pad Desktop ######################################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.core.xPad;
in
{
    options.technet.apps.core.xPad.enable = lib.mkEnableOption "X-Pad desktop app";

    config = lib.mkIf cfg.enable {
        networking.firewall.allowedTCPPorts = [ 27831 ];
        networking.firewall.allowedUDPPorts = [ 27831 5353 ];

        home-manager.users.beatlink.home = {
            packages = [ inputs.x-pad.packages.${pkgs.stdenv.hostPlatform.system}.desktop ];
            persistence."/Storage/Apps/Core/X-Pad".directories = [ ".config/x-pad" ];
        };
    };
}
