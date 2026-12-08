# Tilix ##############################################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.system.tilix;
in
{
    options.technet.apps.system.tilix.enable = lib.mkEnableOption "Tilix tiling terminal emulator";

    config = lib.mkIf cfg.enable {
        technet.desktop.dconf.roots = [ ./dconf ];

        environment.systemPackages = [
            pkgs.tilix
            inputs.halon.packages.${pkgs.stdenv.hostPlatform.system}.halon-tilix-theme
        ];

        home-manager.users.beatlink = {
            home.persistence."/Storage/Apps/Tools/Tilix".directories = [ ];
            xdg.desktopEntries."com.gexperts.Tilix" = {
                name = "Tilix";
                genericName = "Terminal emulator";
                comment = "A tiling terminal for GNOME";
                exec = "${pkgs.tilix}/bin/tilix";
                terminal = false;
                type = "Application";
                startupNotify = true;
                icon = "com.gexperts.Tilix";
                categories = [
                    "System"
                    "TerminalEmulator"
                    "X-GNOME-Utilities"
                ];
                settings = {
                    Keywords = "shell;prompt;command;commandline;cmd;terminal;";
                    StartupWMClass = "Tilix";
                };
                actions = {
                    "new-window" = {
                        name = "New Window";
                        exec = "${pkgs.tilix}/bin/tilix --action=app-new-window";
                    };
                    "new-session" = {
                        name = "New Session";
                        exec = "${pkgs.tilix}/bin/tilix --action=app-new-session";
                    };
                    "preferences" = {
                        name = "Preferences";
                        exec = "${pkgs.tilix}/bin/tilix --preferences";
                    };
                };
            };
        };
    };
}
