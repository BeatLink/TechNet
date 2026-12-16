# Trilium ############################################################################################################################################
#
# Self-hosted Trilium Notes sync server with ETAPI token exposure for X-Monitor and Homepage.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.trilium;
    authelia = config.technet.services.authelia;

    triliumServerPackage = pkgs.trilium-server.overrideAttrs (previous: {
        preFixup = (previous.preFixup or "") + ''
            export PATH=${
                pkgs.patchelf.overrideAttrs (_: rec {
                    version = "0.15.2"; # Newer patchelf overlaps segments and Trilium's node segfaults; nixpkgs#576397 does not fix this one
                    src = pkgs.fetchurl {
                        url = "https://github.com/NixOS/patchelf/releases/download/${version}/patchelf-${version}.tar.bz2";
                        hash = "sha256-F3RfVkFZyOIo/EEtplogSLhGxLa0Igt3y/IkFuAvLXw=";
                    };
                })
            }/bin:$PATH
        '';
    });
in
{
    options.technet.services.trilium = {
        enable = lib.mkEnableOption "Trilium Notes sync server";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "trilium.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 8080;
            description = "Loopback HTTP port for Trilium.";
        };

        instanceName = lib.mkOption {
            type = lib.types.str;
            default = config.networking.hostName;
            description = "Trilium server instance name.";
        };
    };

    config = lib.mkIf cfg.enable {
        technet.filesystems.storage.dependents = [ "trilium-server" ];
        users.users.trilium.uid = 983;
        users.groups.trilium.gid = 980;

        # ETAPI tokens are generated once by hand under Options > ETAPI, then stored here to match.
        sops.secrets.trilium_etapi_token = {
            sopsFile = "${config.technet.security.sops.path}/trilium.yaml";
            group = "x-monitor-credentials"; # Read by whichever X-Monitor transport runs the `cat` — the agent today, x-monitor-access as fallback
            mode = "0440";
        };

        services.trilium-server = {
            enable = true;
            inherit (cfg) instanceName port;
            host = "127.0.0.1";
            dataDir = "/Storage/Services/Trilium/data";
            package = triliumServerPackage;
            environmentFile = lib.mkIf authelia.enable config.sops.templates."trilium-oidc.env".path;
        };

        systemd.services.trilium-stale-config-ini = {
            description = "Move aside a stale Trilium config.ini";
            wantedBy = [ "trilium-server.service" ];
            before = [ "trilium-server.service" ];
            unitConfig.RequiresMountsFor = [ "/Storage/Services/Trilium" ];
            serviceConfig.Type = "oneshot";
            script = ''
                cfg=/Storage/Services/Trilium/data/config.ini
                if [ -f "$cfg" ] && [ ! -L "$cfg" ]; then
                    echo "trilium: replacing stale non-symlink $cfg (was shadowing the Nix-managed config)"
                    mv -f "$cfg" "$cfg.pre-nix-backup"
                fi
            '';
        };

        sops.secrets.trilium_oidc_client_secret = lib.mkIf authelia.enable {
            sopsFile = "${config.technet.security.sops.path}/authelia-oidc-trilium.yaml";
        };
        sops.templates."trilium-oidc.env" = lib.mkIf authelia.enable {
            content = "TRILIUM_OAUTH_CLIENT_SECRET=${config.sops.placeholder.trilium_oidc_client_secret}";
        };
        technet.services.authelia.oidc.clients.trilium = lib.mkIf authelia.enable {
            redirectUri = "https://${cfg.domain}/callback";
            secretDigest = "$pbkdf2-sha512$310000$Ts0k.BwmyMELZpJf5oa6DA$4.MH8LZnpkSASzvIvJp1btX63007t56OdPYnd5oJOaZJwBzAH6lNW1zIlM0XWmIRXjJT5CiJ/o2M/UeohlDUuA";
        };
        systemd.services.trilium-server = lib.mkIf authelia.enable {
            environment = {
                TRILIUM_OAUTH_BASE_URL = "https://${cfg.domain}";
                TRILIUM_OAUTH_CLIENT_ID = "trilium";
                TRILIUM_OAUTH_ISSUER_BASE_URL = "https://${authelia.domain}";
                TRILIUM_OAUTH_ISSUER_NAME = "Authelia";
                # Node trusts only its bundled roots, so Authelia's TechNet-signed certificate fails without the system bundle
                NODE_EXTRA_CA_CERTS = "/etc/ssl/certs/ca-certificates.crt";
            };
        };

        technet.services.nginx.vhosts.trilium = lib.mkIf config.technet.services.nginx.enable {
            inherit (cfg) domain port;
        };

        systemd.tmpfiles.settings."Trilium"."/Storage/Services/Trilium".Z = {
            user = "trilium";
            group = "trilium";
            mode = "0750";
        };
    };
}
