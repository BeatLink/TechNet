# X-Control ##########################################################################################################################################
#
# X-Control server: a KDE Connect peer for the phones and computers, its page and API behind nginx; beatlink signs in through Authelia's OpenID
# Connect, and Heimdall's Authelia registers the client of every host that runs it.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.xControl;
    authelia = config.technet.services.authelia;
    hostLower = lib.toLower config.networking.hostName;
    issuer = "https://auth.heimdall.technet";

    # Each X-Control host's client secret digest; the secrets are x_control_oidc_client_secret in that host's x-control.yaml.
    clients = {
        heimdall = "$pbkdf2-sha512$310000$ffpcnpk9AVleSexhN1/Ukg$eZ379npD3C3UOB45pqLDRsMugc6iKGup8xFKAiy7sk1EiwzQzIEU8aTbZb2ZrjZ8EdzkwI4fl.iJBgWiZMDhoA";
        ragnarok = "$pbkdf2-sha512$310000$ON5EJOCa24j7iji/kqvCww$rbMTyv8o3utU4cXto.xldhApDqpZGjk6n8WA/ovgMDj1DRbHtIBph1yo8vuvBntL4ODh75B1bHjR9TJ9IJlSJA";
    };
    redirectUrl = host: "https://control.${host}.technet/api/auth/oidc/callback";

    # A hash that never verifies, so beatlink exists as the admin but signs in only through Authelia
    admins = pkgs.writeText "x-control-admins" "beatlink:scrypt$disabled\n";
in
{
    imports = [ inputs.x-control.nixosModules.default ];

    options.technet.services.xControl = {
        enable = lib.mkEnableOption "X-Control server";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "control.${hostLower}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 9008;
            description = "Loopback HTTP port for X-Control.";
        };
    };

    config = lib.mkMerge [

        # Authelia Clients ###########################################################################################################################
        (lib.mkIf authelia.enable {
            technet.services.authelia.oidc.clients = lib.mapAttrs' (
                host: secretDigest:
                lib.nameValuePair "x-control-${host}" {
                    redirectUri = redirectUrl host;
                    inherit secretDigest;
                }
            ) clients;
        })

        # Server #####################################################################################################################################
        (lib.mkIf cfg.enable {
            sops.secrets.x_control_oidc_client_secret.sopsFile = "${config.technet.security.sops.path}/x-control.yaml";

            services.x-control = {
                enable = true;
                inherit (cfg) port;
                adminsFile = "${admins}";
                oidc = {
                    inherit issuer;
                    clientId = "x-control-${hostLower}";
                    clientSecretFile = config.sops.secrets.x_control_oidc_client_secret.path;
                    redirectUrl = redirectUrl hostLower;
                    label = "Authelia";
                    passwordSignIn = false;
                };
                syncAddress = "https://${cfg.domain}/api/";
                deviceName = config.networking.hostName;
                openFirewall = true;
            };

            technet.filesystems.storage.dependents = [ "x-control" ];

            environment.persistence."/Storage/Services/X-Control".directories = [
                "/var/lib/private/x-control"
            ];

            # Impermanence leaves the persisted copy world-readable, exposing the device pairings and certificate to every local account
            systemd.services.x-control.serviceConfig.ExecStartPre = [
                "+${pkgs.coreutils}/bin/chmod 0700 /Storage/Services/X-Control"
            ];

            technet.services.nginx.vhosts.control = {
                inherit (cfg) domain port;
                extraConfig = {
                    # A device's first sync sends every row it holds in one call, which can pass nginx's 10M default.
                    extraConfig = "client_max_body_size 256m;";
                };
            };
        })
    ];
}
