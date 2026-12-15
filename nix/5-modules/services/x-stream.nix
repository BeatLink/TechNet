# X-Stream ###########################################################################################################################################
#
# X-Stream private YouTube web app and proxy, and an always-on sync device for subscriptions, playlists, and watch history.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.xStream;
    authelia = config.technet.services.authelia;
in
{
    imports = [ inputs.x-stream.nixosModules.default ];

    options.technet.services.xStream = {
        enable = lib.mkEnableOption "X-Stream web app and sync device";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "stream.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 9005;
            description = "Loopback HTTP port for X-Stream.";
        };

        syncPort = lib.mkOption {
            type = lib.types.port;
            default = 27791;
            description = "Port other devices sync with this one on, over libp2p (TCP and UDP), opened in the firewall.";
        };
    };

    config = lib.mkIf cfg.enable {
        sops.secrets = {
            x_stream_password_hash.sopsFile = "${config.technet.security.sops.path}/x-stream.yaml";
            x_stream_oidc_client_secret = lib.mkIf authelia.enable {
                sopsFile = "${config.technet.security.sops.path}/authelia-oidc.yaml";
            };
        };

        technet.services.authelia.oidc.clients.x-stream = lib.mkIf authelia.enable {
            redirectUri = "https://${cfg.domain}/api/auth/oidc/callback";
            secretDigest = "$pbkdf2-sha512$310000$P/CSHU8L7Ow/v.xDHvx9rw$dScX8aU/r3i44SJznpS.XGBrxJbNdknQ8T2N15xlriLL.j2fk1uYWLyiQ6l6V4C0WNAuxolz.mkUazNx6UHs8g";
        };

        # Moves the old admin's tokens and sessions to the name x-stream.yaml now gives; tokens of a vanished owner are refused
        technet.services.xAppAccounts.renames.x-stream.database = "/var/lib/x-stream/accounts.db";

        services.x-stream = {
            enable = true;
            inherit (cfg) port;
            adminsFile = config.sops.secrets.x_stream_password_hash.path;
            oidc = lib.mkIf authelia.enable {
                issuer = "https://${authelia.domain}";
                clientSecretFile = config.sops.secrets.x_stream_oidc_client_secret.path;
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

        environment.persistence."/Storage/Services/X-Stream".directories = [
            "/var/lib/private/x-stream"
        ];

        # Impermanence leaves the persisted copy world-readable, exposing the watch history to every local account
        systemd.services.x-stream.serviceConfig.ExecStartPre = [
            "+${pkgs.coreutils}/bin/chmod 0700 /Storage/Services/X-Stream"
        ];

        technet.services.nginx.vhosts.x-stream = lib.mkIf config.technet.services.nginx.enable {
            inherit (cfg) domain port;
            extraConfig = {
                # A device's first sync can pass nginx's 10M default, and a video's segments stream back through the server for a
                # browser, so nothing is buffered and a long segment may take past the 60s default.
                extraConfig = ''
                    client_max_body_size 256m;
                    proxy_buffering off;
                    proxy_read_timeout 5m;
                '';
            };
        };
    };
}
