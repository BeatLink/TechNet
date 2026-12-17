# X-Media-Tracker ####################################################################################################################################
#
# X-Media-Tracker web app and sync server; browsers and devices sign in using the accounts file in secrets/2-server/x-media-tracker.yaml.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.xMediaTracker;
    authelia = config.technet.services.authelia;
in
{
    imports = [ inputs.x-media-tracker.nixosModules.default ];

    options.technet.services.xMediaTracker = {
        enable = lib.mkEnableOption "X-Media-Tracker web app and sync server";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "media-tracker.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 9004;
            description = "Loopback HTTP port for X-Media-Tracker.";
        };

        syncPort = lib.mkOption {
            type = lib.types.port;
            default = 27751;
            description = "Port other devices sync with this one on, over libp2p (TCP and UDP), opened in the firewall.";
        };
    };

    config = lib.mkIf cfg.enable {
        sops.secrets = {
            x_media_tracker_password_hash.sopsFile = "${config.technet.security.sops.path}/x-media-tracker.yaml";
            x_media_tracker_oidc_client_secret = lib.mkIf authelia.enable {
                sopsFile = "${config.technet.security.sops.path}/authelia-oidc.yaml";
            };
        };

        technet.services.authelia.oidc.clients.x-media-tracker = lib.mkIf authelia.enable {
            redirectUri = "https://${cfg.domain}/api/auth/oidc/callback";
            secretDigest = "$pbkdf2-sha512$310000$SDgLnIjwyvUrDeRHxknEDg$H5qz.HTLqNIx8b7SYRLJuANgZMcI5fr4kyR/6cDVoktdlweQ.T4.DOyLzQ0kqv81f4ZUyTe3Sbm/pocr2mfLKA";
        };

        services.x-media-tracker = {
            enable = true;
            inherit (cfg) port;
            adminsFile = config.sops.secrets.x_media_tracker_password_hash.path;
            oidc = lib.mkIf authelia.enable {
                issuer = "https://${authelia.domain}";
                clientSecretFile = config.sops.secrets.x_media_tracker_oidc_client_secret.path;
                redirectUrl = "https://${cfg.domain}/api/auth/oidc/callback";
                label = "Authelia";
                passwordSignIn = false;
            };
            syncPort = cfg.syncPort;
        };

        networking.firewall.allowedTCPPorts = [ cfg.syncPort ];
        networking.firewall.allowedUDPPorts = [ cfg.syncPort 5353 ];

        environment.persistence."/Storage/Services/X-Media-Tracker".directories = [
            "/var/lib/private/x-media-tracker"
        ];

        # Impermanence leaves the persisted copy world-readable, exposing the library and its Trakt tokens to every local account
        systemd.services.x-media-tracker.serviceConfig.ExecStartPre = [
            "+${pkgs.coreutils}/bin/chmod 0700 /Storage/Services/X-Media-Tracker"
        ];

        technet.services.nginx.vhosts.x-media-tracker = lib.mkIf config.technet.services.nginx.enable {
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
