# X-Movies ###########################################################################################################################################
#
# X-Movies web app and sync server; the web UI signs in with the owner password in secrets/2-server/x-media-tracker.yaml, kept from X-Media-Tracker.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.xMovies;
    authelia = config.technet.services.authelia;
in
{
    imports = [ inputs.x-movies.nixosModules.default ];

    options.technet.services.xMovies = {
        enable = lib.mkEnableOption "X-Movies web app and sync server";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "movies.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 9004;
            description = "Loopback HTTP port for X-Movies.";
        };

        syncPort = lib.mkOption {
            type = lib.types.port;
            default = 27751;
            description = "Port other devices sync with this one on, over libp2p (TCP and UDP), opened in the firewall.";
        };
    };

    config = lib.mkIf cfg.enable {
        sops.secrets = {
            # X-Media-Tracker's own secrets, kept by the app it became; X-Books and X-Games reuse them too
            x_movies_password_hash = {
                sopsFile = "${config.technet.security.sops.path}/x-media-tracker.yaml";
                key = "x_media_tracker_password_hash";
            };
            x_movies_oidc_client_secret = lib.mkIf authelia.enable {
                sopsFile = "${config.technet.security.sops.path}/authelia-oidc.yaml";
                key = "x_media_tracker_oidc_client_secret";
            };
        };

        technet.services.authelia.oidc.clients.x-movies = lib.mkIf authelia.enable {
            redirectUri = "https://${cfg.domain}/api/auth/oidc/callback";
            secretDigest = "$pbkdf2-sha512$310000$SDgLnIjwyvUrDeRHxknEDg$H5qz.HTLqNIx8b7SYRLJuANgZMcI5fr4kyR/6cDVoktdlweQ.T4.DOyLzQ0kqv81f4ZUyTe3Sbm/pocr2mfLKA";
        };

        services.x-movies = {
            enable = true;
            inherit (cfg) port;
            adminsFile = config.sops.secrets.x_movies_password_hash.path;
            oidc = lib.mkIf authelia.enable {
                issuer = "https://${authelia.domain}";
                clientSecretFile = config.sops.secrets.x_movies_oidc_client_secret.path;
                redirectUrl = "https://${cfg.domain}/api/auth/oidc/callback";
                label = "Authelia";
                passwordSignIn = false;
            };
            syncPort = cfg.syncPort;
        };

        networking.firewall.allowedTCPPorts = [ cfg.syncPort ];
        networking.firewall.allowedUDPPorts = [ cfg.syncPort 5353 ];

        environment.persistence."/Storage/Services/X-Movies".directories = [
            "/var/lib/private/x-movies"
        ];

        # Impermanence leaves the persisted copy world-readable, exposing the library and its Trakt tokens to every local account
        systemd.services.x-movies.serviceConfig.ExecStartPre = [
            "+${pkgs.coreutils}/bin/chmod 0700 /Storage/Services/X-Movies"
        ];

        technet.services.nginx.vhosts.x-movies = lib.mkIf config.technet.services.nginx.enable {
            inherit (cfg) domain port;
            extraConfig = {
                # A large library's refresh or Trakt import can pass nginx's 60s default, and a device's first sync its 10M one.
                extraConfig = ''
                    proxy_read_timeout 5m;
                    client_max_body_size 256m;
                '';
            };
        };
    };
}
