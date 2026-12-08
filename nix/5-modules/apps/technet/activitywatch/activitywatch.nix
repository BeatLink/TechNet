# ActivityWatch Launcher #############################################################################################################################

{ config, lib, ... }:
let
    cfg = config.technet.apps.technet.activitywatch;
in
{
    options.technet.apps.technet.activitywatch.enable =
        lib.mkEnableOption "ActivityWatch desktop launcher and local nginx vhost";

    config = lib.mkIf cfg.enable {
        technet.services.nginx.vhosts.activitywatch = {
            port = 5600;
            forceSSL = true;
            proxyHeaders = false;
        };

        home-manager.users.beatlink.home.file = {
            ".local/share/icons/activitywatch.png".source = ./activitywatch.png;
            ".local/share/applications/activitywatch.desktop".text = ''
                [Desktop Entry]
                Name=ActivityWatch
                Exec=firefox https://activitywatch.heimdall.technet
                Comment=Time tracking across Odin and Thor
                Terminal=false
                PrefersNonDefaultGPU=false
                Icon=activitywatch.png
                Categories=Utility
                Type=Application
            '';
        };
    };
}
