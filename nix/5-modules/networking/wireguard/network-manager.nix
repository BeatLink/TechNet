# WireGuard over NetworkManager ######################################################################################################################
#
# The split- and full-tunnel profiles a roaming host uses to reach the hub, whose key comes from its identity, with DNS from the Pi-hole.
# NetworkManager owns the interface here, so the tunnel follows whatever network the host is on; the networkd setup beside this is for hosts
# whose tunnel must also come up in the initrd.
#

{
    config,
    lib,
    inputs,
    technetHosts,
    ...
}:
let
    hub = lib.head (lib.attrValues (lib.filterAttrs (_: host: host.wireguard.server) technetHosts));
    piHole = lib.head (
        lib.attrNames (
            lib.filterAttrs (
                _: system: system.config.technet.services.piHole.enable
            ) inputs.self.nixosConfigurations
        )
    );
    dns = "${technetHosts.${piHole}.addresses.wireguard};";
in
{
    options.technet.networking.wireguard.networkManager.enable =
        lib.mkEnableOption "the TechNet WireGuard profiles in NetworkManager";

    config = lib.mkIf config.technet.networking.wireguard.networkManager.enable {
        assertions = [
            {
                assertion = config.technet.networking.networkManager.enable;
                message = "technet.networking.wireguard.networkManager needs technet.networking.networkManager.";
            }
        ];

        # The peer endpoint is the home connection's dynamic-DNS name, picked up as $TECHNET_DDNS_HOSTNAME rather than a literal.
        technet.networking.ddns.enable = true;
        networking.firewall = {
            trustedInterfaces = [ "wireguard0" ];
            checkReversePath = false; # The full tunnel routes everything through wireguard0 by policy, which the reverse-path check reads as spoofed
        };
        sops.secrets.wireguard_private_key.sopsFile = "${config.technet.security.sops.path}/networkmanager.yaml";

        # Substituted into the profiles by ensureProfiles, so neither the key nor the house's name reaches the store; an unset variable would
        # leave a profile with an empty key, so this file has to be present.
        sops.templates."networkmanager-wireguard.env" = {
            content = ''
                WIREGUARD_PRIVATE_KEY=${config.sops.placeholder.wireguard_private_key}
                TECHNET_DDNS_HOSTNAME=${config.sops.placeholder.ddns_hostname}
            '';
        };

        networking.networkmanager.ensureProfiles.environmentFiles = [
            config.sops.templates."networkmanager-wireguard.env".path
        ];

        networking.networkmanager.ensureProfiles.profiles = {
            "TechNet WireGuard (Split Tunnel)" = {
                connection = {
                    id = "TechNet Wireguard (Split Tunnel)";
                    type = "wireguard";
                    interface-name = "wireguard0";
                    autoconnect = "true";
                };

                wireguard = {
                    private-key = "$WIREGUARD_PRIVATE_KEY";
                    listen-port = "51820";
                    peer-routes = "true";
                };
                "wireguard-peer.${hub.wireguard.publicKey}" = {
                    endpoint = "$TECHNET_DDNS_HOSTNAME:51820";
                    persistent-keepalive = 25;
                    allowed-ips = "10.100.100.0/24";
                };
                ipv4 = {
                    method = "manual";
                    inherit dns;
                    dns-priority = 2;
                };
                ipv6.method = "ignore";
            };

            "TechNet WireGuard (Full Tunnel)" = {
                connection = {
                    id = "TechNet Wireguard (Full Tunnel)";
                    type = "wireguard";
                    interface-name = "wireguard0";
                };

                wireguard = {
                    private-key = "$WIREGUARD_PRIVATE_KEY";
                    listen-port = "51820";
                    peer-routes = "true";
                };
                "wireguard-peer.${hub.wireguard.publicKey}" = {
                    endpoint = "$TECHNET_DDNS_HOSTNAME:51820";
                    persistent-keepalive = 25;
                    allowed-ips = "0.0.0.0/0";
                };
                ipv4 = {
                    method = "manual";
                    inherit dns;
                    dns-priority = 2;
                };
                ipv6.method = "ignore";
            };
        };
    };
}
