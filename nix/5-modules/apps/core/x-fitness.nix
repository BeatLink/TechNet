# X-Fitness Desktop ##################################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.core.xFitness;
    x-fitness = inputs.x-fitness.packages.${pkgs.stdenv.hostPlatform.system}.desktop;
in
{
    options.technet.apps.core.xFitness.enable = lib.mkEnableOption "X-Fitness desktop app";

    config = lib.mkIf cfg.enable {
        # The API token Claude Code sends to the X-Fitness server's MCP endpoint, made on the server's Your account page.
        sops.secrets.x_fitness_mcp_token = {
            sopsFile = "${config.technet.security.sops.path}/x-fitness.yaml";
            owner = "beatlink";
        };

        technet.desktop.apps.x-fitness = {
            description = "X-Fitness";
            command = "/run/current-system/sw/bin/x-fitness-desktop";
            args = [ "--hidden" ];
            desktopFile = "${x-fitness}/share/applications/x-fitness.desktop";
            socket = "$HOME/.config/x-fitness/SingletonSocket";
        };

        # X-App's programs.x-fitness installs the app set to sync on its port (23931) and opens it on TCP and UDP, with mDNS
        programs.x-fitness = {
            enable = true;
            openFirewall = true;
        };

        home-manager.users.beatlink.home = {
            persistence."/Storage/Apps/Core/X-Fitness".directories = [ ".config/x-fitness" ];
        };
    };
}
