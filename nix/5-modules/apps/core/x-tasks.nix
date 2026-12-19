# X-Tasks Desktop ####################################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.core.xTasks;
    x-tasks = inputs.x-tasks.packages.${pkgs.stdenv.hostPlatform.system}.desktop;
in
{
    options.technet.apps.core.xTasks.enable = lib.mkEnableOption "X-Tasks desktop app";

    config = lib.mkIf cfg.enable {
        technet.desktop.apps.x-tasks = {
            description = "X-Tasks";
            command = "/run/current-system/sw/bin/x-tasks-desktop";
            desktopFile = "${x-tasks}/share/applications/x-tasks.desktop";
            socket = "$HOME/.config/x-tasks/SingletonSocket";
        };

        # X-App's programs.x-tasks installs the app set to sync on its port (23928) and opens it on TCP and UDP, with mDNS
        programs.x-tasks = {
            enable = true;
            openFirewall = true;
        };

        home-manager.users.beatlink.home = {
            persistence."/Storage/Apps/Core/X-Tasks".directories = [ ".config/x-tasks" ];
        };
    };
}
