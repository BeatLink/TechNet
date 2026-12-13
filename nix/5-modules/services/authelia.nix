# Authelia ###########################################################################################################################################
#
# Single sign-on for the host's web UIs. A vhost opts in with `technet.services.nginx.vhosts.<name>.authelia`, and nginx asks Authelia whether
# each request is signed in. Accounts are users_database.yml in secrets/2-server/authelia.yaml; the session cookie covers <host>.technet.
#

{ config, lib, ... }:
let
    cfg = config.technet.services.authelia;
    hostName = lib.toLower config.networking.hostName;
    secretsFile = "${config.technet.security.sops.path}/authelia.yaml";
    stateDirectory = "/var/lib/authelia-main";
    secret = {
        sopsFile = secretsFile;
        owner = "authelia-main";
    };
in
{
    options.technet.services.authelia = {
        enable = lib.mkEnableOption "Authelia single sign-on for this host's nginx vhosts";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "auth.${hostName}.technet";
            defaultText = lib.literalExpression ''"auth.<host>.technet"'';
            description = "HTTPS hostname of the sign-in portal.";
        };

        cookieDomain = lib.mkOption {
            type = lib.types.str;
            default = "${hostName}.technet";
            defaultText = lib.literalExpression ''"<host>.technet"'';
            description = "Domain the session cookie covers; every gated vhost must sit under it.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 9091;
            description = "Loopback HTTP port for Authelia.";
        };

        policy = lib.mkOption {
            type = lib.types.enum [
                "one_factor"
                "two_factor"
            ];
            default = "two_factor";
            description = "What a gated vhost asks for: a password alone, or a password and a TOTP code or passkey.";
        };
    };

    config = lib.mkIf cfg.enable {
        sops.secrets = {
            authelia_jwt_secret = secret;
            authelia_session_secret = secret;
            authelia_storage_encryption_key = secret;
            authelia_users = secret;
        };

        services.authelia.instances.main = {
            enable = true;
            secrets = {
                jwtSecretFile = config.sops.secrets.authelia_jwt_secret.path;
                sessionSecretFile = config.sops.secrets.authelia_session_secret.path;
                storageEncryptionKeyFile = config.sops.secrets.authelia_storage_encryption_key.path;
            };
            settings = {
                theme = "auto";
                server.address = "tcp://127.0.0.1:${toString cfg.port}/";
                log.level = "info";

                authentication_backend = {
                    password_reset.disable = true;
                    file.path = config.sops.secrets.authelia_users.path;
                };

                totp.issuer = cfg.cookieDomain;
                webauthn = {
                    disable = false;
                    display_name = "TechNet";
                    enable_passkey_login = true;
                };

                access_control = {
                    default_policy = cfg.policy;
                    rules = [
                        {
                            domain = "*.${cfg.cookieDomain}";
                            policy = "bypass";
                            networks = [
                                "127.0.0.1/32"
                                "::1/128"
                                "${config.technet.host.addresses.lan}/32"
                                "${config.technet.host.addresses.wireguard}/32"
                            ];
                        }
                    ];
                };

                session.cookies = [
                    {
                        domain = cfg.cookieDomain;
                        authelia_url = "https://${cfg.domain}";
                        inactivity = "1d";
                        expiration = "1w";
                        remember_me = "1M";
                    }
                ];

                regulation = {
                    max_retries = 5;
                    find_time = "10m";
                    ban_time = "1h";
                };

                storage.local.path = "${stateDirectory}/db.sqlite3";
                notifier.filesystem.filename = "${stateDirectory}/notifications.txt";
            };
        };

        users.users.authelia-main.uid = 939;
        users.groups.authelia-main.gid = 939;

        environment.persistence."/Storage/Services/Authelia".directories = [
            {
                directory = stateDirectory;
                user = "authelia-main";
                group = "authelia-main";
                mode = "0700";
            }
        ];

        technet.services.nginx.vhosts.auth = lib.mkIf config.technet.services.nginx.enable {
            inherit (cfg) domain port;
            forceSSL = true;
        };
    };
}
