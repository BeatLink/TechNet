# Authelia ###########################################################################################################################################
#
# Single sign-on for the host's web UIs. A vhost opts in with `technet.services.nginx.vhosts.<name>.authelia`, and nginx asks Authelia whether
# each request is signed in. Accounts are users_database.yml in secrets/2-server/authelia.yaml; the session cookie covers <host>.technet.
# Apps that speak OpenID Connect register under `oidc.clients` instead, with their secrets in authelia-oidc.yaml.
#

{ config, lib, ... }:
let
    cfg = config.technet.services.authelia;
    hostName = lib.toLower config.networking.hostName;
    secretsFile = "${config.technet.security.sops.path}/authelia.yaml";
    oidcSecretsFile = "${config.technet.security.sops.path}/authelia-oidc.yaml";
    oidc = cfg.oidc.clients != { };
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

        oidc.clients = lib.mkOption {
            default = { };
            description = "OpenID Connect clients, keyed by client ID; any client turns the provider on.";
            type = lib.types.attrsOf (
                lib.types.submodule {
                    options = {
                        redirectUri = lib.mkOption {
                            type = lib.types.str;
                            description = "Where the client receives the sign-in's answer.";
                        };
                        secretDigest = lib.mkOption {
                            type = lib.types.str;
                            description = "PBKDF2 digest of the client's secret, from `authelia crypto hash generate pbkdf2 --variant sha512`.";
                        };
                    };
                }
            );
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
            authelia_oidc_hmac_secret = lib.mkIf oidc (secret // { sopsFile = oidcSecretsFile; });
            authelia_oidc_issuer_key = lib.mkIf oidc (secret // { sopsFile = oidcSecretsFile; });
        };

        services.authelia.instances.main = {
            enable = true;
            secrets = {
                jwtSecretFile = config.sops.secrets.authelia_jwt_secret.path;
                sessionSecretFile = config.sops.secrets.authelia_session_secret.path;
                storageEncryptionKeyFile = config.sops.secrets.authelia_storage_encryption_key.path;
                oidcHmacSecretFile = lib.mkIf oidc config.sops.secrets.authelia_oidc_hmac_secret.path;
                oidcIssuerPrivateKeyFile = lib.mkIf oidc config.sops.secrets.authelia_oidc_issuer_key.path;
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
                                # Pi-hole hands out Heimdall's link-local AAAA, so its own requests to its vhosts arrive from this address
                                "fe80::223:24ff:fedf:10/128"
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

                identity_providers.oidc = lib.mkIf oidc {
                    claims_policies.username.id_token = [
                        "preferred_username"
                        "email"
                        "name"
                    ];
                    clients = lib.mapAttrsToList (id: client: {
                        client_id = id;
                        client_name = id;
                        client_secret = client.secretDigest;
                        public = false;
                        authorization_policy = cfg.policy;
                        consent_mode = "implicit";
                        require_pkce = true;
                        pkce_challenge_method = "S256";
                        redirect_uris = [ client.redirectUri ];
                        scopes = [
                            "openid"
                            "profile"
                            "email"
                        ];
                        # X-App reads the user name from the ID token, which carries no profile claims without this policy
                        claims_policy = "username";
                        token_endpoint_auth_method = "client_secret_basic";
                    }) cfg.oidc.clients;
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
