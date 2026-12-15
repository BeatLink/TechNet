# X-Budget ###########################################################################################################################################
#
# X-Budget web app and an always-on sync device; the web UI signs in with the owner password in secrets/2-server/x-budget.yaml.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.xBudget;
    authelia = config.technet.services.authelia;
in
{
    imports = [ inputs.x-budget.nixosModules.default ];

    options.technet.services.xBudget = {
        enable = lib.mkEnableOption "X-Budget web app and sync device";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "budget.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 9006;
            description = "Loopback HTTP port for X-Budget.";
        };

        syncPort = lib.mkOption {
            type = lib.types.port;
            default = 27741;
            description = "Port other devices sync with this one on, over libp2p (TCP and UDP), opened in the firewall.";
        };
    };

    config = lib.mkIf cfg.enable {
        sops.secrets = {
            x_budget_password_hash.sopsFile = "${config.technet.security.sops.path}/x-budget.yaml";
            x_budget_oidc_client_secret = lib.mkIf authelia.enable {
                sopsFile = "${config.technet.security.sops.path}/authelia-oidc.yaml";
            };
        };

        technet.services.authelia.oidc.clients.x-budget = lib.mkIf authelia.enable {
            redirectUri = "https://${cfg.domain}/api/auth/oidc/callback";
            secretDigest = "$pbkdf2-sha512$310000$RM91eUijA1xwEENVQre1TQ$SWq7ii87NVMgq06tx3p0KdSysgJgj3AIoVq21mkAjFCVKWzJfgJixxc0v1XzWvHee/q4hn.aez.9/Tf4X102Sg";
        };

        services.x-budget = {
            enable = true;
            inherit (cfg) port;
            adminsFile = config.sops.secrets.x_budget_password_hash.path;
            oidc = lib.mkIf authelia.enable {
                issuer = "https://${authelia.domain}";
                clientSecretFile = config.sops.secrets.x_budget_oidc_client_secret.path;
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

        environment.persistence."/Storage/Services/X-Budget".directories = [
            "/var/lib/private/x-budget"
        ];

        # Impermanence leaves the persisted copy world-readable, exposing the budget database to every local account
        systemd.services.x-budget.serviceConfig.ExecStartPre = [
            "+${pkgs.coreutils}/bin/chmod 0700 /Storage/Services/X-Budget"
        ];

        technet.services.nginx.vhosts.x-budget = lib.mkIf config.technet.services.nginx.enable {
            inherit (cfg) domain port;
            extraConfig = {
                # A device's first sync sends every row it holds in one call, which can pass nginx's 10M default.
                extraConfig = "client_max_body_size 256m;";
            };
        };
    };
}
