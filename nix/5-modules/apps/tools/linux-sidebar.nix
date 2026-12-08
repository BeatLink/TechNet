# Linux Sidebar ######################################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.tools.linuxSidebar;

    # WebKit divides by the DRM refresh rate, which is 0 while an output is connected but unlit, so pin it to the timer vblank monitor
    linux-sidebar =
        inputs.linux-sidebar.packages.${pkgs.stdenv.hostPlatform.system}.linux-sidebar.overrideAttrs
            (old: {
                preFixup = (old.preFixup or "") + ''
                    gappsWrapperArgs+=(--set WEBKIT_FORCE_VBLANK_TIMER 1)
                '';
            });
in
{
    options.technet.apps.tools.linuxSidebar.enable = lib.mkEnableOption "Linux Sidebar desktop utility";

    config = lib.mkIf cfg.enable {
        technet.desktop.apps.linux-sidebar = {
            description = "Linux Sidebar";
            command = "${linux-sidebar}/bin/linux-sidebar";
            desktopFile = "${linux-sidebar}/share/applications/linux-sidebar.desktop";
        };

        sops.secrets.x_tasks_access_token = {
            sopsFile = "${config.technet.security.sops.path}/x-tasks.yaml";
            owner = "beatlink";
        };

        home-manager.users.beatlink = {
            imports = [ inputs.linux-sidebar.homeManagerModules.default ];

            programs.linux-sidebar = {
                enable = true;
                package = linux-sidebar;
                autostart = false; # technet.desktop.apps starts it instead, once the display answers
            };

            home.persistence = {
                "/Storage/Apps/Tools/LinuxSidebar".directories = [
                    ".config/linux-sidebar"
                    ".local/share/linux-sidebar"
                ];
                "/Storage/Apps/Tools/SidebarScratchpad".directories = [ ".config/sidebar-scratchpad" ];
            };
        };
    };
}
