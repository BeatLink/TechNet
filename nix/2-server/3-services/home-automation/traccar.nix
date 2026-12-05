# Traccar ############################################################################################################################################
#
# The GPS tracking server, receiving over the OsmAnd protocol alone: Thor posts its geoclue fix to port 5055, and no other decoder is started.
#
# 5055 is open over wireguard0, a trusted interface, and on the LAN, where split DNS sends Thor at home; the device id in each report is what Traccar
# matches against a device, not the firewall.
#
# Devices and users live only in the database -- there is no declarative provisioning of either. Two things therefore have to be done once in the web
# UI: add a device whose identifier is `thor`, and add a read-only `x-monitor` user whose password matches secrets/2-server/traccar.yaml, which is what the
# device-staleness monitor authenticates as.
#
{ config, ... }:
{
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
                port = "9280";
                url = "traccar.heimdall.technet";
            };

            # An allow-list rather than the whole decoder set, so the only port this listens on is the one Thor reports to
            protocols.enable = "osmand";
            osmand.port = "5055";
        };
    };

    networking.firewall.interfaces.lan0.allowedTCPPorts = [ 5055 ];

    environment.persistence."/Storage/Services/Traccar".directories = [ "/var/lib/private/traccar" ];

    technet.services.nginx.vhosts.traccar = {
        domain = "traccar.heimdall.technet";
        port = 9280;
    };
}
