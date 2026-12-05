# DDNS Hostname ######################################################################################################################################
#
# The home connection has no static address, so a dynamic-DNS name stands in for it: the WireGuard endpoint every roaming host dials, the record X-Monitor
# keeps current, and the name Pi-hole pins to a LAN address indoors. That name identifies the house, so it is a secret rather than a literal.
#
# Each module that renders the name turns this on, so only a host that uses it receives it. Nothing reads the file directly -- consumers render it into whatever shape they need through a sops
# template, which is what keeps the name out of the nix store and lets each of them own the rendered file as its own service user.
#

{ config, lib, ... }:
{
    options.technet.networking.ddns.enable =
        lib.mkEnableOption "the home connection's dynamic-DNS name, decrypted for the modules that render it";

    config = lib.mkIf config.technet.networking.ddns.enable {
        sops.secrets.ddns_hostname.sopsFile = "${config.technet.security.sops.commonPath}/ddns.yaml";
    };
}
