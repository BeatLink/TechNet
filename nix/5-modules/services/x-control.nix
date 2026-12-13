# X-Control ##########################################################################################################################################
#
# X-Control server: a KDE Connect peer for the phones and computers, its page and API behind nginx; sign-in uses the accounts in x-control.yaml.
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
in
{
    imports = [ inputs.x-control.nixosModules.default ];

    options.technet.services.xControl = {
        enable = lib.mkEnableOption "X-Control server";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "control.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 9008;
            description = "Loopback HTTP port for X-Control.";
        };
    };

    config = lib.mkIf cfg.enable {
        sops.secrets.x_control_admins.sopsFile = "${config.technet.security.sops.path}/x-control.yaml";

        services.x-control = {
            enable = true;
            inherit (cfg) port;
            adminsFile = config.sops.secrets.x_control_admins.path;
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
    };
}
