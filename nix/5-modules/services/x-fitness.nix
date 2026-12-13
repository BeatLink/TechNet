# X-Fitness ##########################################################################################################################################
#
# X-Fitness web app and sync server; browsers and devices sign in using the accounts file in secrets/2-server/x-fitness.yaml.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.xFitness;
    authelia = config.technet.services.authelia;
in
{
    imports = [ inputs.x-fitness.nixosModules.default ];

    options.technet.services.xFitness = {
        enable = lib.mkEnableOption "X-Fitness web app and sync server";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "fitness.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 9003;
            description = "Loopback HTTP port for X-Fitness.";
        };
    };

    config = lib.mkIf cfg.enable {
        sops.secrets = {
            x_fitness_password_hash.sopsFile = "${config.technet.security.sops.path}/x-fitness.yaml";
            x_fitness_oidc_client_secret = lib.mkIf authelia.enable {
                sopsFile = "${config.technet.security.sops.path}/authelia-oidc.yaml";
            };
        };

        technet.services.authelia.oidc.clients.x-fitness = lib.mkIf authelia.enable {
            redirectUri = "https://${cfg.domain}/api/auth/oidc/callback";
            secretDigest = "$pbkdf2-sha512$310000$g4tYk8ogmVcayJBcy/8rDw$0NHWUm6Hjv0xROR8Gm5rMIRmSlJ6KVGGvxPe8b0Q8uI2L4SuwhRx/wIyHvjBRzChcyc0.QkhU/THVFEz79fGoA";
        };

        services.x-fitness = {
            enable = true;
            inherit (cfg) port;
            adminsFile = config.sops.secrets.x_fitness_password_hash.path;
            oidc = lib.mkIf authelia.enable {
                issuer = "https://${authelia.domain}";
                clientSecretFile = config.sops.secrets.x_fitness_oidc_client_secret.path;
                redirectUrl = "https://${cfg.domain}/api/auth/oidc/callback";
                label = "Authelia";
                passwordSignIn = false;
            };
            # Where paired devices reach this server's sync, through nginx below.
            syncAddress = "https://${cfg.domain}/api/";
        };

        environment.persistence."/Storage/Services/X-Fitness".directories = [
            "/var/lib/private/x-fitness"
        ];

        # Impermanence leaves the persisted copy world-readable, exposing the fitness database to every local account
        systemd.services.x-fitness.serviceConfig.ExecStartPre = [
            "+${pkgs.coreutils}/bin/chmod 0700 /Storage/Services/X-Fitness"
        ];

        # Until X-App's module allows AF_NETLINK, mDNS peer discovery's os.networkInterfaces() call crashes the server at start
        systemd.services.x-fitness.serviceConfig.RestrictAddressFamilies = lib.mkForce [
            "AF_INET"
            "AF_INET6"
            "AF_NETLINK"
            "AF_UNIX"
        ];

        technet.services.nginx.vhosts.x-fitness = lib.mkIf config.technet.services.nginx.enable {
            inherit (cfg) domain port;
            extraConfig = {
                # A device's first sync sends every row it holds in one call, which can pass nginx's 10M default.
                extraConfig = "client_max_body_size 256m;";
            };
        };
    };
}
