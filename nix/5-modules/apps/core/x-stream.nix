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
        # Devices sync with this one over libp2p on 27791, TCP and UDP; mDNS (5353) lets local devices find it.
        networking.firewall.allowedTCPPorts = [ 27791 ];
        networking.firewall.allowedUDPPorts = [ 27791 5353 ];

        home-manager.users.beatlink.home = {
            packages = [ inputs.x-stream.packages.${pkgs.stdenv.hostPlatform.system}.desktop ];
            persistence."/Storage/Apps/Core/X-Stream".directories = [ ".config/x-stream" ];
        };
    };
}
