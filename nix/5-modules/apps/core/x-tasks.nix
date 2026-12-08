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
            command = "${x-tasks}/bin/x-tasks-desktop";
            desktopFile = "${x-tasks}/share/applications/x-tasks.desktop";
            socket = "$HOME/.config/x-tasks/SingletonSocket";
        };

        home-manager.users.beatlink.home = {
            packages = [ x-tasks ];
            persistence."/Storage/Apps/Core/X-Tasks".directories = [ ".config/x-tasks" ];
        };
    };
}
