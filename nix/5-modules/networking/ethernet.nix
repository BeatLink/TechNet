# Ethernet ###########################################################################################################################################
#
# The wired link under networkd, named lan0 whatever its driver or slot, so addresses, firewall rules and the tunnel's recovery loop follow the
# NIC onto different hardware. It takes an address by DHCP unless given a static one.
#

{ config, lib, ... }:
let
    cfg = config.technet.networking.ethernet;
in
{
    options.technet.networking.ethernet = {
        enable = lib.mkEnableOption "the wired link as lan0 under networkd";

        mac = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = ''
                MAC address of the NIC to name lan0. Null matches any physical wired NIC, which is only safe while the host has one: a second,
                or a USB Ethernet adapter, would claim the same name.
            '';
        };

        assignMac = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "MAC address to give the NIC in place of its own, for a machine whose NIC shares one with another host. Applied at boot.";
        };

        address = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            example = "192.168.0.2/24";
            description = "Static address with prefix length, or null to take one by DHCP.";
        };

        gateway = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Default gateway for a static address.";
        };

        metric = lib.mkOption {
            type = lib.types.nullOr lib.types.int;
            default = null;
            description = "Metric of the default route through the gateway.";
        };

        wakeOnLan = lib.mkEnableOption "waking from off by a magic packet, which the driver otherwise turns off at every boot";

        initrdWaitOnline = lib.mkEnableOption "holding the initrd's network-online until lan0 is routable, for a host unlocked over the network";
    };

    config = lib.mkIf cfg.enable {
        networking.useNetworkd = true;
        systemd.network = {
            enable = true;

            links."01-lan" = {
                matchConfig =
                    if cfg.mac != null then
                        { MACAddress = cfg.mac; }
                    else
                        {
                            Type = "ether";
                            Kind = "!*";
                        };
                linkConfig = {
                    Name = "lan0";
                    WakeOnLan = lib.mkIf cfg.wakeOnLan "magic";
                }
                // lib.optionalAttrs (cfg.assignMac != null) { MACAddress = cfg.assignMac; };
            };

            networks."01-lan0" = {
                matchConfig.Name = "lan0";
                linkConfig.RequiredForOnline = "routable";
            }
            // (
                if cfg.address == null then
                    { networkConfig.DHCP = "ipv4"; }
                else
                    {
                        address = [ cfg.address ];
                        routes = lib.optional (cfg.gateway != null) (
                            { Gateway = cfg.gateway; } // lib.optionalAttrs (cfg.metric != null) { Metric = cfg.metric; }
                        );
                    }
            );
        };

        boot.initrd.systemd.network.wait-online.extraArgs = lib.mkIf cfg.initrdWaitOnline [
            "--interface=lan0:routable"
        ];
    };
}
