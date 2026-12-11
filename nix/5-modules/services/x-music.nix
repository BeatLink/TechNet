# X-Music ############################################################################################################################################
#
# X-Music web app and sync server scanning and streaming /Storage/Files/15-Fun/Music to browsers and paired devices.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.xMusic;
in
{
    imports = [ inputs.x-music.nixosModules.default ];

    options.technet.services.xMusic = {
        enable = lib.mkEnableOption "X-Music web app and sync server";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "music.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 9007;
            description = "Loopback HTTP port for X-Music.";
        };
    };

    config = lib.mkIf cfg.enable {
        sops.secrets.x_music_password_hash.sopsFile = "${config.technet.security.sops.path}/x-music.yaml";

        services.x-music = {
            enable = true;
            inherit (cfg) port;
            adminsFile = config.sops.secrets.x_music_password_hash.path;
            # Where paired devices reach this server's sync, through nginx below.
            syncAddress = "https://${cfg.domain}/api/";
        };

        environment.persistence."/Storage/Services/X-Music".directories = [
            "/var/lib/private/x-music"
        ];

        systemd.services.x-music.serviceConfig = {
            # Impermanence leaves the persisted copy world-readable, exposing the library and play history to every local account
            ExecStartPre = [
                "+${pkgs.coreutils}/bin/chmod 0700 /Storage/Services/X-Music"
            ];
            # The music is world-readable (storage.nix), so the service's dynamic user reads it; it never writes there.
            ReadOnlyPaths = [ "/Storage/Files/15-Fun/Music" ];
        };

        technet.services.nginx.vhosts.x-music = lib.mkIf config.technet.services.nginx.enable {
            inherit (cfg) domain port;
            extraConfig = {
                # A device's first sync can pass nginx's 10M default, and a song streams through for as long as it plays, so nothing is buffered
                # and a paused <audio> element may leave the connection quiet past the 60s default.
                extraConfig = ''
                    client_max_body_size 256m;
                    proxy_buffering off;
                    proxy_read_timeout 1h;
                '';
            };
        };
    };
}
