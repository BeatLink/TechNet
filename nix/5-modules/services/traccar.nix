# Traccar ############################################################################################################################################
#
# GPS tracking server receiving OsmAnd protocol fixes on port 5055 over WireGuard and LAN, with no other decoders enabled.
#

{
    config,
    lib,
    ...
}:
let
    cfg = config.technet.services.traccar;
in
{
    options.technet.services.traccar = {
        enable = lib.mkEnableOption "Traccar GPS tracking server";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "traccar.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 9280;
            description = "Loopback HTTP port for the Traccar web UI.";
        };

        osmandPort = lib.mkOption {
            type = lib.types.port;
            default = 5055;
            description = "TCP port for incoming OsmAnd GPS reports.";
        };
    };

    config = lib.mkIf cfg.enable {
        technet.filesystems.storage.dependents = [ "traccar" ];
        # Read by whichever X-Monitor transport runs the `cat` -- the agent today, x-monitor-access as fallback
        sops.secrets.traccar_x_monitor_password = {
            sopsFile = "${config.technet.security.sops.path}/traccar.yaml";
            group = "x-monitor-credentials";
            mode = "0440";
        };

        services.traccar = {
            enable = true;
            settings = {
                web = {
                    port = toString cfg.port;
                    url = cfg.domain;
                };

                # An allow-list rather than the whole decoder set, so the only port this listens on is the one Thor reports to
                protocols.enable = "osmand";
                osmand.port = toString cfg.osmandPort;
            };
        };

        networking.firewall.interfaces.lan0.allowedTCPPorts = [ cfg.osmandPort ];

        environment.persistence."/Storage/Services/Traccar".directories = [ "/var/lib/private/traccar" ];

        technet.services.nginx.vhosts.traccar = lib.mkIf config.technet.services.nginx.enable {
            inherit (cfg) domain port;
        };
    };
}
