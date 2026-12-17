# X-Games ############################################################################################################################################
#
# X-Games web app and an always-on sync device; the web UI signs in with the owner password in secrets/2-server/x-media-tracker.yaml.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.xGames;
    authelia = config.technet.services.authelia;
in
{
    imports = [ inputs.x-games.nixosModules.default ];

    options.technet.services.xGames = {
        enable = lib.mkEnableOption "X-Games web app and sync device";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "games.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 9010;
            description = "Loopback HTTP port for X-Games.";
        };

        syncPort = lib.mkOption {
            type = lib.types.port;
            default = 27821;
            description = "Port other devices sync with this one on, over libp2p (TCP and UDP), opened in the firewall.";
        };
    };

    config = lib.mkIf cfg.enable {
        sops.secrets = {
            # X-Media-Tracker's own secrets, reused for the app split out of it; a rotation there changes this one too
            x_games_password_hash = {
                sopsFile = "${config.technet.security.sops.path}/x-media-tracker.yaml";
                key = "x_media_tracker_password_hash";
            };
            x_games_oidc_client_secret = lib.mkIf authelia.enable {
                sopsFile = "${config.technet.security.sops.path}/authelia-oidc.yaml";
                key = "x_media_tracker_oidc_client_secret";
            };
        };

        technet.services.authelia.oidc.clients.x-games = lib.mkIf authelia.enable {
            redirectUri = "https://${cfg.domain}/api/auth/oidc/callback";
            secretDigest = "$pbkdf2-sha512$310000$SDgLnIjwyvUrDeRHxknEDg$H5qz.HTLqNIx8b7SYRLJuANgZMcI5fr4kyR/6cDVoktdlweQ.T4.DOyLzQ0kqv81f4ZUyTe3Sbm/pocr2mfLKA";
        };

        services.x-games = {
            enable = true;
            inherit (cfg) port;
            adminsFile = config.sops.secrets.x_games_password_hash.path;
            oidc = lib.mkIf authelia.enable {
                issuer = "https://${authelia.domain}";
                clientSecretFile = config.sops.secrets.x_games_oidc_client_secret.path;
                redirectUrl = "https://${cfg.domain}/api/auth/oidc/callback";
                label = "Authelia";
                passwordSignIn = false;
            };
            # Devices sync with this one over libp2p on this port, TCP and UDP, opened below. The web UI stays
            # behind nginx; openFirewall is left off because it would also open the loopback web port.
            syncPort = cfg.syncPort;
        };

        networking.firewall.allowedTCPPorts = [ cfg.syncPort ];
        # mDNS (5353) lets devices on the local network find it.
        networking.firewall.allowedUDPPorts = [ cfg.syncPort 5353 ];

        environment.persistence."/Storage/Services/X-Games".directories = [
            "/var/lib/private/x-games"
        ];

        # Impermanence leaves the persisted copy world-readable, exposing the library and its store tokens to every local account
        systemd.services.x-games.serviceConfig.ExecStartPre = [
            "+${pkgs.coreutils}/bin/chmod 0700 /Storage/Services/X-Games"
        ];

        technet.services.nginx.vhosts.x-games = lib.mkIf config.technet.services.nginx.enable {
            inherit (cfg) domain port;
            extraConfig = {
                # A large import can pass nginx's 60s default, and a device's first sync its 10M one.
                extraConfig = ''
                    proxy_read_timeout 5m;
                    client_max_body_size 256m;
                '';
            };
        };
    };
}
