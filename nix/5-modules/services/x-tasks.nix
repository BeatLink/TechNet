# X-Tasks ############################################################################################################################################
#
# X-Tasks web app and an always-on sync device; the web UI signs in with the owner password in secrets/2-server/x-tasks.yaml.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.xTasks;
    authelia = config.technet.services.authelia;
in
{
    imports = [ inputs.x-tasks.nixosModules.default ];

    options.technet.services.xTasks = {
        enable = lib.mkEnableOption "X-Tasks web app and sync server";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "tasks.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 9002;
            description = "Loopback HTTP port for X-Tasks.";
        };

        syncPort = lib.mkOption {
            type = lib.types.port;
            default = 23928;
            description = "Port other devices sync with this one on, over libp2p (TCP and UDP), opened in the firewall.";
        };
    };

    config = lib.mkIf cfg.enable {
        sops.secrets = {
            x_tasks_password_hash.sopsFile = "${config.technet.security.sops.path}/x-tasks.yaml";
            x_tasks_oidc_client_secret = lib.mkIf authelia.enable {
                sopsFile = "${config.technet.security.sops.path}/authelia-oidc.yaml";
            };
        };

        technet.services.authelia.oidc.clients.x-tasks = lib.mkIf authelia.enable {
            redirectUri = "https://${cfg.domain}/api/auth/oidc/callback";
            secretDigest = "$pbkdf2-sha512$310000$Qma3hXEBobRo.ebIGCGYIQ$yNAkcc4JDuWBap.vjoLvdOnT2Ah/lN.B9fNIo5BvBGgiQoTwcWCS95SkjQe.xtViBC.1uQxbWMLeUrfDrkMbYw";
        };

        services.x-tasks = {
            enable = true;
            inherit (cfg) port;
            adminsFile = config.sops.secrets.x_tasks_password_hash.path;
            oidc = lib.mkIf authelia.enable {
                issuer = "https://${authelia.domain}";
                clientSecretFile = config.sops.secrets.x_tasks_oidc_client_secret.path;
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

        environment.persistence."/Storage/Services/X-Tasks".directories = [
            "/var/lib/private/x-tasks-server"
        ];

        # Impermanence leaves the persisted copy world-readable, exposing the task database to every local account
        systemd.services.x-tasks.serviceConfig.ExecStartPre = [
            "+${pkgs.coreutils}/bin/chmod 0700 /Storage/Services/X-Tasks"
        ];

        technet.services.nginx.vhosts.x-tasks = lib.mkIf config.technet.services.nginx.enable {
            inherit (cfg) domain port;
            extraConfig = {
                # A device's first sync sends every row it holds in one call, which can pass nginx's 10M default.
                extraConfig = "client_max_body_size 256m;";
            };
        };
    };
}
