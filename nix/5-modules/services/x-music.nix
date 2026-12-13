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
    authelia = config.technet.services.authelia;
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
        sops.secrets = {
            x_music_password_hash.sopsFile = "${config.technet.security.sops.path}/x-music.yaml";
            x_music_oidc_client_secret = lib.mkIf authelia.enable {
                sopsFile = "${config.technet.security.sops.path}/authelia-oidc.yaml";
            };
        };

        technet.services.authelia.oidc.clients.x-music = lib.mkIf authelia.enable {
            redirectUri = "https://${cfg.domain}/api/auth/oidc/callback";
            secretDigest = "$pbkdf2-sha512$310000$lyBOuvrbrE9NF8BfANBWxA$8IAVfyZMJjWIpu10f7UXrHI8iMt3fc05BRDpAPAf7blJxMyrE6Qa5/R4Sr9jJHtiBYj0mcmTv/M4tx2cgFfeZQ";
        };

        # Moves the old admin's tokens and sessions to the name x-music.yaml now gives; tokens of a vanished owner are refused
        technet.services.xAppAccounts.renames.x-music.database = "/var/lib/x-music/accounts.db";

        services.x-music = {
            enable = true;
            inherit (cfg) port;
            adminsFile = config.sops.secrets.x_music_password_hash.path;
            oidc = lib.mkIf authelia.enable {
                issuer = "https://${authelia.domain}";
                clientSecretFile = config.sops.secrets.x_music_oidc_client_secret.path;
                redirectUrl = "https://${cfg.domain}/api/auth/oidc/callback";
                label = "Authelia";
                passwordSignIn = false;
            };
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
