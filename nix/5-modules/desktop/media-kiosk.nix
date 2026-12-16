# Media Kiosk ########################################################################################################################################
#
# Boots a host without a desktop straight into Jellyfin Desktop in TV mode, fullscreen under cage on tty1, as its own kiosk user.
# The kiosk's home holds the signed-in server and lives under /Storage/Services/Media-Kiosk, so a root rollback does not sign it out.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.desktop.mediaKiosk;
    home = "/var/lib/media-kiosk";
in
{
    options.technet.desktop.mediaKiosk = {
        enable = lib.mkEnableOption "Jellyfin Desktop as a cage kiosk on tty1";

        user = lib.mkOption {
            type = lib.types.str;
            default = "kiosk";
            description = "Account the kiosk session runs as.";
        };
    };

    config = lib.mkIf cfg.enable {
        users = {
            groups.${cfg.user}.gid = 1001;
            users.${cfg.user} = {
                uid = 1001;
                isNormalUser = true;
                group = cfg.user;
                inherit home;
                createHome = true;
                extraGroups = [
                    "audio"
                    "render"
                    "video"
                ];
            };
        };

        services.cage = {
            enable = true;
            inherit (cfg) user;
            program = "${lib.getExe pkgs.jellyfin-media-player} --tv --fullscreen";
            extraArguments = [
                "-d"
                "-s"
            ];
        };

        technet.media.audio.enable = true;

        systemd.services.cage-tty1 = {
            # graphical.target is never reached on a host whose default is multi-user.target
            wantedBy = [ "multi-user.target" ];
            serviceConfig = {
                Restart = "always";
                RestartSec = 5;
            };
        };

        technet.filesystems.storage.dependents = [ "cage-tty1" ];

        environment.persistence."/Storage/Services/Media-Kiosk".directories = [
            {
                directory = home;
                inherit (cfg) user;
                group = cfg.user;
                mode = "0700";
            }
        ];
    };
}
