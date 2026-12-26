# X-Pad ##############################################################################################################################################
#
# X-Pad web app and an always-on sync device; the web UI signs in with the owner password in secrets/2-server/x-pad.yaml.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.xPad;
    authelia = config.technet.services.authelia;
in
{
    imports = [ inputs.x-pad.nixosModules.default ];

    options.technet.services.xPad = {
        enable = lib.mkEnableOption "X-Pad web app and sync device";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "pad.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 9011;
            description = "Loopback HTTP port for X-Pad.";
        };

        syncPort = lib.mkOption {
            type = lib.types.port;
            default = 27831;
            description = "Port other devices sync with this one on, over libp2p (TCP and UDP), opened in the firewall.";
        };
    };

    config = lib.mkIf cfg.enable {
        sops.secrets = {
            x_pad_password_hash.sopsFile = "${config.technet.security.sops.path}/x-pad.yaml";
            x_pad_oidc_client_secret = lib.mkIf authelia.enable {
                sopsFile = "${config.technet.security.sops.path}/x-pad.yaml";
            };
        };

        technet.services.authelia.oidc.clients.x-pad = lib.mkIf authelia.enable {
            redirectUri = "https://${cfg.domain}/api/auth/oidc/callback";
            secretDigest = "$pbkdf2-sha512$310000$m.j96K/iko4VqjcoKrNqOA$kt7.vgH8d4QDapQYhUNjCkufc5xJ5wkma2xlOBD0K/jmhRlt9.1I2i5oqIgKY1UpkK94/ZS99mX9BZnt8IYs3A";
        };

        services.x-pad = {
            enable = true;
            inherit (cfg) port;
            adminsFile = config.sops.secrets.x_pad_password_hash.path;
            oidc = lib.mkIf authelia.enable {
                issuer = "https://${authelia.domain}";
                clientSecretFile = config.sops.secrets.x_pad_oidc_client_secret.path;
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
        networking.firewall.allowedUDPPorts = [
            cfg.syncPort
            5353
        ];

        environment.persistence."/Storage/Services/X-Pad".directories = [
            "/var/lib/private/x-pad"
        ];

        # Impermanence leaves the persisted copy world-readable, exposing the pad to every local account
        systemd.services.x-pad.serviceConfig.ExecStartPre = [
            "+${pkgs.coreutils}/bin/chmod 0700 /Storage/Services/X-Pad"
        ];

        technet.services.nginx.vhosts.x-pad = lib.mkIf config.technet.services.nginx.enable {
            inherit (cfg) domain port;
        };
    };
}
