# WireGuard over systemd-networkd
#
# The TechNet's tunnel on hosts whose WireGuard must also come up in the initrd for remote unlock. The interface, its address and its peers come
# from the identities: the host whose identity sets wireguard.server is the hub, every other host with a key is a peer of the hub, and each
# client dials the hub alone. The hub also relays between peers and out to the internet.
#
# The initrd half loads the private key from sops into the initrd, mirrors the booted system's networkd config there, and runs a recovery loop
# that bounces the tunnel when it comes up dead. A link reports "routable" as soon as it has an address, even when it carries no traffic, so the
# tunnel is probed by pinging through it. The loop runs on a timer from 45s into the initrd until switch-root, which stops every initrd unit.
# The usual failure is the interface coming up before DNS, so a peer endpoint never resolves and is silently dropped; `networkctl reconfigure`
# does NOT re-resolve it, only a full networkd restart does. Hence restart first, reconfigure only as a last resort.
#
# The hub probes the LAN gateway, since a peer may legitimately be down or still locked itself; a client probes the hub through the tunnel.
#

{
    config,
    lib,
    pkgs,
    technetHosts,
    ...
}:
let
    cfg = config.technet.networking.wireguard.networkd;
    self = config.technet.host;

    initrdSystemd = config.boot.initrd.systemd.package;

    keyPath = config.sops.secrets.wireguard_private_key.path;

    interface = "wireguard0";
    netdev = "01-wireguard";
    port = 51820;
    prefixLength = lib.last (lib.splitString "/" cfg.subnet);

    isHub = self.wireguard.server;
    hubs = lib.filterAttrs (_: host: host.wireguard.server) technetHosts;
    hub = lib.head (lib.attrValues hubs);
    peers = lib.filterAttrs (
        _: host:
        !host.wireguard.server && host.wireguard.publicKey != null && host.addresses.wireguard != null
    ) technetHosts;

    # Keeps the tunnel's old name: a new one is unrendered when the next switch installs the bootloader, which fails that switch.
    peerTemplate = "wg0-peer.conf";
    peerRelPath = "systemd/network/${netdev}.netdev.d/50-peer.conf";
    peerPath = "/etc/${peerRelPath}";

    pingArgs = lib.concatStringsSep " " (
        [
            "-c1"
            "-W3"
        ]
        ++ lib.optionals (cfg.probe.interface != null) [
            "-I"
            cfg.probe.interface
        ]
        ++ [ cfg.probe.address ]
    );

    reconfigure = lib.concatMapStringsSep "\n" (
        link: "${initrdSystemd}/bin/networkctl reconfigure ${link} || true"
    ) cfg.reconfigureLinks;

    relayRules =
        action:
        lib.concatMapStrings (uplink: ''
            iptables -t nat -${action} POSTROUTING -o ${uplink} -j MASQUERADE
            ip46tables -${action} FORWARD -i ${uplink} -o ${interface} -j ACCEPT
        '') cfg.relay.uplinks
        + ''
            ip46tables -${action} FORWARD -i ${interface} -j ACCEPT
        '';

    # Ahead of the trusted-interface and relay rules, so an isolated peer can be reached but cannot reach out. Each is removed before it is added,
    # since a firewall reload runs the start commands again without the stop commands.
    isolationRules =
        action:
        lib.concatStrings (
            lib.mapAttrsToList
                (
                    _: host:
                    lib.concatMapStrings
                        (
                            chain:
                            let
                                rule = "${chain} -i ${interface} -s ${host.addresses.wireguard} -m conntrack ! --ctstate ESTABLISHED,RELATED -j DROP";
                            in
                            ''
                                iptables -D ${rule} 2> /dev/null || true
                            ''
                            + lib.optionalString (action == "A") ''
                                iptables -I ${rule}
                            ''
                        )
                        [
                            "INPUT"
                            "FORWARD"
                        ]
                )
                (
                    lib.filterAttrs (_: host: host.wireguard.isolated && host.addresses.wireguard != null) technetHosts
                )
        );
in
{
    options.technet.networking.wireguard.networkd = {
        enable = lib.mkEnableOption "the TechNet tunnel over networkd, up in the initrd for remote unlock, with a recovery loop";

        sopsFile = lib.mkOption {
            type = lib.types.path;
            default = "${config.technet.security.sops.path}/wireguard.yaml";
            defaultText = lib.literalExpression ''"''${config.technet.security.sops.path}/wireguard.yaml"'';
            description = "sops file holding wireguard_private_key, copied into the initrd via boot.initrd.secrets because sops does not run there.";
        };

        subnet = lib.mkOption {
            type = lib.types.str;
            default = "10.100.100.0/24";
            description = "The tunnel's subnet: a client routes it into the tunnel, and each address takes its prefix length.";
        };

        probe = {
            address = lib.mkOption {
                type = lib.types.str;
                default = hub.addresses.wireguard;
                defaultText = lib.literalExpression "the hub's WireGuard address";
                description = "Address the recovery loop pings to decide whether the network is actually carrying traffic.";
            };

            interface = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = if isHub then null else interface;
                defaultText = lib.literalExpression ''"wireguard0" on a client, null on the hub'';
                description = "Interface to force the probe out of (ping -I), or null to let routing choose, as for a probe of the LAN.";
            };
        };

        reconfigureLinks = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ interface ];
            description = "Links to `networkctl reconfigure` as a last resort, after restarting networkd has failed to bring traffic back.";
        };

        relay.uplinks = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ "lan0" ];
            description = "On the hub, the links peers' traffic is masqueraded out of and forwarded back in from.";
        };
    };

    config = lib.mkIf cfg.enable (
        lib.mkMerge [
            {
                assertions = [
                    {
                        assertion = lib.length (lib.attrNames hubs) == 1;
                        message = "Exactly one identity must set technet.host.wireguard.server.";
                    }
                    {
                        assertion = self.addresses.wireguard != null;
                        message = "technet.networking.wireguard.networkd needs this host's technet.host.addresses.wireguard.";
                    }
                ];

                networking.useNetworkd = true;
                networking.firewall.trustedInterfaces = [ interface ];

                sops.secrets.wireguard_private_key = {
                    inherit (cfg) sopsFile;
                    owner = "systemd-network";
                    group = "systemd-network";
                };

                systemd.network.netdevs.${netdev} = {
                    netdevConfig = {
                        Kind = "wireguard";
                        Name = interface;
                    };
                    wireguardConfig = {
                        PrivateKeyFile = keyPath;
                        ListenPort = port;
                    };
                };

                systemd.network.networks.${netdev} = {
                    matchConfig.Name = interface;
                    address = [ "${self.addresses.wireguard}/${prefixLength}" ];
                };
            }

            # Hub ####################################################################################################################################
            (lib.mkIf isHub {
                systemd.network.netdevs.${netdev}.wireguardPeers = lib.mapAttrsToList (
                    _: host:
                    {
                        PublicKey = host.wireguard.publicKey;
                        AllowedIPs = [ "${host.addresses.wireguard}/32" ];
                    }
                    // lib.optionalAttrs host.wireguard.keepalive { PersistentKeepalive = 25; }
                ) peers;

                systemd.network.networks.${netdev}.networkConfig.IPv4Forwarding = true;
                boot.kernel.sysctl."net.ipv4.conf.all.forwarding" = true;

                networking.firewall = {
                    allowedUDPPorts = [ port ];
                    checkReversePath = false; # Relayed peer traffic arrives on the tunnel for addresses routed elsewhere, which the check drops
                    extraCommands = relayRules "A" + isolationRules "A";
                    extraStopCommands = relayRules "D" + isolationRules "D";
                };
            })

            # Client #################################################################################################################################
            # The hub's endpoint is the home connection's dynamic-DNS name, a secret, so the whole [WireGuardPeer] section is rendered from sops
            # into a netdev drop-in rather than the store, and copied into the initrd the same way the private key is. Drop-ins are parsed after
            # the main file, so this is the only peer the interface has.
            (lib.mkIf (!isHub) {
                technet.networking.ddns.enable = true;

                sops.templates.${peerTemplate} = {
                    content = ''
                        [WireGuardPeer]
                        PublicKey=${hub.wireguard.publicKey}
                        AllowedIPs=${cfg.subnet}
                        Endpoint=${config.sops.placeholder.ddns_hostname}:${toString port}
                        PersistentKeepalive=25
                    '';
                    owner = "systemd-network";
                    group = "systemd-network";
                };

                environment.etc.${peerRelPath}.source = config.sops.templates.${peerTemplate}.path;

                # The bootloader installs before activation renders this, so the first switch that adds it fails; run `test` once, then `switch`.
                boot.initrd.secrets.${peerPath} = config.sops.templates.${peerTemplate}.path;
            })

            {
                systemd.network.enable = true;

                boot.initrd = {
                    availableKernelModules = [ "wireguard" ];

                    # Sops doesn't work in initrd so we use boot.initrd.secrets
                    secrets."${keyPath}" = keyPath;

                    systemd = {
                        # ping is used by initrd-wireguard-recover to tell a genuinely working
                        # link from one that is merely "routable" but carrying no traffic.
                        storePaths = [ "${pkgs.iputils}/bin/ping" ];

                        services = {
                            # The initrd appender copies secrets in as root, but networkd reads them as systemd-network.
                            fix_wireguard_key_perms = {
                                description = "Set permissions for the wireguard secrets copied into the initrd";
                                wantedBy = [ "initrd.target" ];
                                after = [ "initrd-nixos-copy-secrets.service" ];
                                before = [ "systemd-networkd.service" ];
                                unitConfig.DefaultDependencies = "no";
                                serviceConfig.Type = "oneshot";
                                script = ''
                                    chown systemd-network:systemd-network "${keyPath}"
                                ''
                                + lib.optionalString (!isHub) ''
                                    chown systemd-network:systemd-network "${peerPath}"
                                '';
                            };

                            "initrd-wireguard-recover" = {
                                description = "Bounce the wireguard tunnel if it is not carrying traffic";
                                # Stopped by the switch-root isolate like every initrd unit; the conflict keeps a restart from landing mid-handover.
                                before = [ "initrd-switch-root.target" ];
                                conflicts = [ "initrd-switch-root.target" ];
                                unitConfig.DefaultDependencies = "no";
                                serviceConfig = {
                                    Type = "oneshot";
                                    # The switch-root isolate kills a run in progress, and without this the failure survives into the booted system.
                                    SuccessExitStatus = "0 SIGTERM";
                                };
                                script = ''
                                    carrying() {
                                        ${pkgs.iputils}/bin/ping ${pingArgs} > /dev/null 2>&1
                                    }

                                    if carrying; then
                                        echo "wireguard-recover: carrying traffic, nothing to do"
                                        exit 0
                                    fi

                                    echo "wireguard-recover: no traffic, restarting systemd-networkd"
                                    ${initrdSystemd}/bin/systemctl restart systemd-networkd || true
                                    sleep 10

                                    if carrying; then
                                        echo "wireguard-recover: recovered after networkd restart"
                                        exit 0
                                    fi

                                    echo "wireguard-recover: still no traffic, reconfiguring links as a last resort"
                                    ${reconfigure}
                                    sleep 10
                                    if carrying; then
                                        echo "wireguard-recover: recovered after reconfigure"
                                    else
                                        echo "wireguard-recover: still down, will retry on next timer tick" >&2
                                    fi
                                    exit 0
                                '';
                            };

                        };

                        timers."initrd-wireguard-recover" = {
                            description = "Timer to bounce the wireguard tunnel while stuck in initrd";
                            timerConfig = {
                                OnBootSec = "45s";
                                OnUnitActiveSec = "60s";
                                Unit = "initrd-wireguard-recover.service";
                            };
                            before = [ "initrd-switch-root.target" ];
                            conflicts = [ "initrd-switch-root.target" ];
                            unitConfig.DefaultDependencies = "no";
                            wantedBy = [ "timers.target" ];
                        };

                        # Sets up systemd-networkd in initrd using the same configuration from the booted system's network stack
                        network = config.systemd.network;
                    };
                };
            }
        ]
    );
}
