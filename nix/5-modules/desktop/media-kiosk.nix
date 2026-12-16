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

    # Points the default Jellyfin Desktop profile at the server, so it connects on launch instead of asking for an address.
    setServer = pkgs.writeShellScript "media-kiosk-set-server" ''
        set -eu
        data=${home}/.local/share/jellyfin-desktop
        mkdir -p "$data"
        [ -s "$data/profiles.json" ] || echo '{"defaultProfile":"kiosk"}' > "$data/profiles.json"
        profile="$data/profiles/$(${lib.getExe pkgs.jq} -r .defaultProfile "$data/profiles.json")"
        mkdir -p "$profile"
        [ -s "$profile/profile.json" ] || echo '{"name":"Kiosk"}' > "$profile/profile.json"
        conf="$profile/jellyfin-desktop.conf"
        # A version other than the app's own makes it replace the file with defaults, so the seed is only for a profile that has none yet
        [ -s "$conf" ] || echo '{"version":7,"sections":{}}' > "$conf"
        ${lib.getExe pkgs.jq} --arg url ${lib.escapeShellArg cfg.server} '.sections.main.userWebClient = $url' "$conf" > "$conf.tmp"
        mv "$conf.tmp" "$conf"
    '';
in
{
    options.technet.desktop.mediaKiosk = {
        enable = lib.mkEnableOption "Jellyfin Desktop as a cage kiosk on tty1";

        user = lib.mkOption {
            type = lib.types.str;
            default = "kiosk";
            description = "Account the kiosk session runs as.";
        };

        server = lib.mkOption {
            type = lib.types.str;
            default = "http://127.0.0.1:${toString config.technet.services.jellyfin.port}";
            description = "Jellyfin server the kiosk connects to on launch.";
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
                ExecStartPre = [ setServer ];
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
