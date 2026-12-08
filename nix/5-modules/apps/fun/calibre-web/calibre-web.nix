# Calibre Web Launcher ###############################################################################################################################

{ config, lib, ... }:
let
    cfg = config.technet.apps.fun.calibreWeb;
in
{
    options.technet.apps.fun.calibreWeb.enable =
        lib.mkEnableOption "Calibre Web desktop launcher shortcut";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home.file = {
            ".local/share/icons/calibre-web.png".source = ./calibre-web.png;
            ".local/share/applications/calibre-web.desktop".text = ''
                [Desktop Entry]
                Name=Calibre Web
                Exec=firefox https://calibre-web.heimdall.technet
                Comment=
                Terminal=false
                PrefersNonDefaultGPU=false
                Icon=calibre-web.png
                Categories=Office
                Type=Application
            '';
        };
    };
}
