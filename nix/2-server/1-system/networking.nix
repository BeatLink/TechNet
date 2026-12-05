# Networking
#
# Wireguard is a simple, high performance VPN that allows each device in the TechNet to securely connect with each other and to
# connect to the internet via a secure relay through Heimdall. It also allows the server to be accessed during boot for remote decryption
#
# The systemd.network configuration is used over networking or networkmanager as it has support for wireguard in initrd. Also, Systemd
# doesn't really separate networking between initrd and the main system so all networking is configured here. Subsequently, changing
# network settings will usually require a restart (since the wireguard private key can only really be accessed from initrd)
#
# This link helped a lot with getting this configuration working: https://flo-the.dev/posts/wireguard/
#
# The initrd wireguard key handling and the tunnel recovery loop come from nix/5-modules/networking/wireguard/networkd.nix; what is left here is
# Heimdall-specific -- its identity, the NAT/forwarding that makes it the relay, and the peer table for the whole TechNet.
#

{
    config,
    ...
}:
{
    technet.networking.wireguard.networkd = {
        enable = true;
        sopsFile = "${config.technet.security.sops.path}/wireguard.yaml";
        # Heimdall is the wireguard server, so peers dial in to it: what actually
        # has to work for remote access is the LAN. Probe the gateway, not a peer --
        # a peer may legitimately be down or still locked itself.
        probe.address = "192.168.0.1";
        reconfigureLinks = [
            "lan0"
            "wireguard0"
        ];
        # Ethernet NIC drivers: Intel onboard and Realtek
        kernelModules = [
            "e1000e"
            "r8169"
        ];
    };

    # Prevents conflicts with pihole
    services.resolved = {
        enable = true;
        settings.Resolve = {
            DNSStubListener = false;
            # Keys under settings.Resolve are written to resolved.conf verbatim, so
            # this must be resolved's own spelling. The camelCase `fallbackDns` was
            # silently ignored ("Unknown key 'fallbackDns'") leaving no fallback at all.
            FallbackDNS = [
                "8.8.8.8"
                "1.1.1.1"
            ];
        };
    };

    networking = {
        nameservers = [
            "10.100.100.1"
        ];
        firewall = {
            checkReversePath = false; # Relayed peer traffic arrives on wireguard0 for addresses routed elsewhere, which the reverse-path check drops
            allowedUDPPorts = [ 51820 ]; # Allows Wireguard on Firewall
            extraCommands = ''
                iptables -t nat -A POSTROUTING -o lan0 -j MASQUERADE
                iptables -t nat -A POSTROUTING -o wlp2s0 -j MASQUERADE
                ip46tables -A FORWARD -i lan0 -o wireguard0 -j ACCEPT
                ip46tables -A FORWARD -i wireguard0 -j ACCEPT
            '';
            #flush the chain then remove it
            extraStopCommands = ''
                iptables -t nat -D POSTROUTING -o lan0 -j MASQUERADE
                iptables -t nat -D POSTROUTING -o wlp2s0 -j MASQUERADE
                ip46tables -D FORWARD -i lan0 -o wireguard0 -j ACCEPT
                ip46tables -D FORWARD -i wireguard0 -j ACCEPT
            '';
            trustedInterfaces = [ "wireguard0" ];

        };
        # Pi-hole answers Heimdall's own loopback queries with every address a host has, so the fleet is pinned to its WireGuard addresses here.
        hosts = {
            "10.100.100.2" = [ "odin.technet" ];
            "10.100.100.3" = [ "hela.technet" ];
            "10.100.100.4" = [ "thor.technet" ];
            "10.100.100.5" = [ "thorx.technet" ];
            "10.100.100.6" = [ "ragnarok.technet" ];
        };
    };
    boot.kernel.sysctl."net.ipv4.conf.all.forwarding" = true; # Enables routing between peers for wireguard

    systemd = {
        network = {
            # Named by type, not by PCI slot, so the address and firewall rules follow the wired NIC onto different hardware
            links."01-lan" = {
                matchConfig = {
                    Type = "ether";
                    Kind = "!*";
                };
                linkConfig.Name = "lan0";
            };
            netdevs."01-wireguard" = {
                netdevConfig = {
                    Kind = "wireguard";
                    Name = "wireguard0";
                };
                wireguardConfig = {
                    PrivateKeyFile = config.sops.secrets.wireguard_private_key.path;
                    ListenPort = 51820;
                };
                wireguardPeers = [
                    {
                        # Laptop
                        PublicKey = "WlTdwgmdSvXTGjB+kaOkZEV9vyOk/fKELv3IkRdJOAE=";
                        AllowedIPs = [ "10.100.100.2/32" ];
                        PersistentKeepalive = 25;
                    }
                    {
                        # Tablet
                        PublicKey = "rvOxr8WYaQRMHI8Ic0Td6mBOTwkI9U842AHkLrZDDkQ=";
                        AllowedIPs = [ "10.100.100.3/32" ];
                        PersistentKeepalive = 25;
                    }
                    {
                        # PinePhone
                        PublicKey = "3HLX2V7Z1+40bXbetzOt/K8BX7/65my77j0SlwIBDXo=";
                        AllowedIPs = [ "10.100.100.4/32" ];
                        # No keepalive: a packet queued for a sleeping phone sets off a handshake retry every 5s, and the phone keeps its own NAT path open.
                    }
                    {
                        # Phone
                        PublicKey = "/TCFjby/XxSkAQxuWcL5Kv5ggOlYJtloyU+z1I8wGWs=";
                        AllowedIPs = [ "10.100.100.5/32" ];
                        PersistentKeepalive = 25;
                    }
                    {
                        # Backup Server
                        PublicKey = "rntfoR0iPjL90MhrwIFOVI0hSoZ8hHj8A512Q4+1hk4=";
                        AllowedIPs = [ "10.100.100.6/32" ];
                        PersistentKeepalive = 25;
                    }
                    {
                        # Google Glass
                        PublicKey = "S6sFSgVR1Tri6DRk3RlkitsDofnTteTbHLpUHnyMHAQ=";
                        AllowedIPs = [ "10.100.100.7/32" ];
                        PersistentKeepalive = 25;
                    }
                    {
                        # Bedroom Light
                        PublicKey = "9LaDCzP+4z/RtsvsnfpjZXit/jO/uXX5WkfVoTg6jk8=";
                        AllowedIPs = [ "10.100.100.10/32" ];
                        PersistentKeepalive = 25;
                    }
                    {
                        # Kitchen Light
                        PublicKey = "VyrLnuEuy91wfmB/HKkNwWd4IgfNqAQJgRJMARsTsn4=";
                        AllowedIPs = [ "10.100.100.11/32" ];
                        PersistentKeepalive = 25;
                    }
                    {
                        # Bathroom Light
                        PublicKey = "pI+KOi59lfvgQ8PmtynyK7xuLb6uO0/4wBCsNwUCIT0=";
                        AllowedIPs = [ "10.100.100.12/32" ];
                        PersistentKeepalive = 25;
                    }
                    {
                        # Bedroom Desk Light
                        PublicKey = "91uAfJkcMhoSomuhbySJAIT7JaisG2un7DdYJRFDZ24=";
                        AllowedIPs = [ "10.100.100.13/32" ];
                        PersistentKeepalive = 25;
                    }
                    {
                        # Outside Light
                        PublicKey = "YshQyFj6/TWY6BhJzJ1LDwEOWelnkVH34fqxbvvqsAE=";
                        AllowedIPs = [ "10.100.100.14/32" ];
                        PersistentKeepalive = 25;
                    }
                    {
                        # Spare Bulb
                        PublicKey = "DpDA12iZrKftLcstYevFFzUkT+h77ZjUXhXHQ8CHG18=";
                        AllowedIPs = [ "10.100.100.15/32" ];
                        PersistentKeepalive = 25;
                    }
                    {
                        # Fan IR
                        PublicKey = "Vu/SGB9mvrlVO2BsWrGVH8x548MBMZmQ+nTWnLtowns=";
                        AllowedIPs = [ "10.100.100.16/32" ];
                        PersistentKeepalive = 25;
                    }
                    {
                        # Fan Socket
                        PublicKey = "R/KQHjZWDt+zDhCZMPiuVUQlbtaEKaL8LThzsOZbYSc=";
                        AllowedIPs = [ "10.100.100.17/32" ];
                        PersistentKeepalive = 25;
                    }
                    {
                        # Ragnarok Socket
                        PublicKey = "oKg4d4atr/kVlXgfoKWqNPE/mGMo+uRhjJE4wPSUF2Q=";
                        AllowedIPs = [ "10.100.100.18/32" ];
                        PersistentKeepalive = 25;
                    }
                    {
                        # Bathroom Light Sensor
                        PublicKey = "YUUKohrU/e0qzl9kM+HxB7A+fey7dnOq7e+sbjdoYDk=";
                        AllowedIPs = [ "10.100.100.19/32" ];
                        PersistentKeepalive = 25;
                    }
                    {
                        # Bedroom Light Sensor
                        PublicKey = "M2lsrnSfXEYydot27rsoNhHE3c6Mkq2rL6OfzGBjNwI=";
                        AllowedIPs = [ "10.100.100.20/32" ];
                        PersistentKeepalive = 25;
                    }
                    {
                        # eNET Server
                        PublicKey = "VGMPRz95JuRtQMTYV2ANAF7AuDZU/igJgZB8ZZSAUXI=";
                        AllowedIPs = [ "10.100.100.52/32" ];
                        PersistentKeepalive = 25;
                    }
                    {
                        #Work Laptop
                        PublicKey = "1J9wofO7+gHgkNAOMl51K3WmMknle/2b0dGT8jVLdAo=";
                        AllowedIPs = [ "10.100.100.51/32" ];
                        PersistentKeepalive = 25;
                    }
                ];
            };
            networks = {
                "01-lan0" = {
                    matchConfig.Name = "lan0";
                    address = [ "192.168.0.2/24" ];
                    routes = [
                        {
                            Gateway = "192.168.0.1";
                            # Between the Thor hotspot's 100 and home Wi-Fi's 2048, so wifi-failover's route wins
                            Metric = 1024;
                        }
                    ];
                    linkConfig.RequiredForOnline = "routable";
                };
                "01-wireguard" = {
                    matchConfig.Name = "wireguard0";
                    address = [ "10.100.100.1/24" ];
                    networkConfig = {
                        IPv4Forwarding = true;
                    };
                };
            };
        };
    };

}
