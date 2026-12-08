# X-Budget ###########################################################################################################################################
#
# X-Budget web app and sync server; browsers and devices sign in using the accounts file in secrets/2-server/x-budget.yaml.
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
in
{
    imports = [ inputs.x-budget.nixosModules.default ];

    options.technet.services.xBudget = {
        enable = lib.mkEnableOption "X-Budget web app and sync server";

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
    };

    config = lib.mkIf cfg.enable {
        sops.secrets.x_budget_password_hash.sopsFile = "${config.technet.security.sops.path}/x-budget.yaml";

        services.x-budget = {
            enable = true;
            inherit (cfg) port;
            adminsFile = config.sops.secrets.x_budget_password_hash.path;
            # Where paired devices reach this server's sync, through nginx below.
            syncAddress = "https://${cfg.domain}/api/";
        };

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
