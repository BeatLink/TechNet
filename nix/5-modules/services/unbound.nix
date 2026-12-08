# Unbound ############################################################################################################################################
#
# Validating, recursive, caching DNS resolver backing Pi-hole with DNSSEC and periodic root-hints updates.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.unbound;
in
{
    options.technet.services.unbound = {
        enable = lib.mkEnableOption "Unbound recursive DNS resolver";

        port = lib.mkOption {
            type = lib.types.port;
            default = 5335;
            description = "UDP/TCP port Unbound listens on.";
        };

        interfaces = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [
                config.technet.host.addresses.wireguard
                "127.0.0.1"
            ];
            description = "IP addresses Unbound binds to.";
        };
    };

    config = lib.mkIf cfg.enable {
        technet.filesystems.storage.dependents = [
            "unbound"
            "unbound-root-hints"
        ];
        users.users.unbound.uid = 982;
        users.groups.unbound.gid = 979;

        # dig, for X-Monitor's `unbound` plugin to issue a live resolution probe.
        environment.systemPackages = [ pkgs.dnsutils ];

        services.unbound = {
            enable = true;
            stateDir = "/Storage/Services/Unbound";
            # Plain UNIX socket for `unbound-control`; access is gated by the `unbound` group rather than TLS certs.
            localControlSocketPath = "/run/unbound/unbound.ctl";
            settings = {
                server = {
                    # Network
                    interface = cfg.interfaces;
                    inherit (cfg) port;
                    do-ip4 = true;
                    do-ip6 = false;
                    do-udp = true;
                    do-tcp = true;

                    # Privacy
                    hide-identity = true;
                    hide-version = true;
                    qname-minimisation = true;

                    # Performance
                    prefetch = true;
                    prefetch-key = true;
                    num-threads = 2;
                    so-rcvbuf = "1m";

                    # DNSSEC
                    auto-trust-anchor-file = "/Storage/Services/Unbound/root.key";

                    # Root hints
                    root-hints = "/Storage/Services/Unbound/root.hints";

                    # Hardening
                    harden-glue = true;
                    harden-dnssec-stripped = true;
                    harden-large-queries = true;
                    harden-referral-path = true;
                    use-caps-for-id = true;

                    # Access control
                    access-control = [
                        "127.0.0.1/32 allow"
                        "0.0.0.0/0 refuse"
                    ];

                    # Cache
                    cache-min-ttl = 3600;
                    cache-max-ttl = 86400;
                    msg-cache-size = "50m";
                    rrset-cache-size = "100m";
                };
            };
        };

        # Fetch root hints periodically
        systemd.services.unbound-root-hints = {
            description = "Update Unbound root hints";
            serviceConfig = {
                Type = "oneshot";
                ExecStart = "/bin/sh -c 'curl -o /Storage/Services/Unbound/root.hints https://www.internic.net/domain/named.root'";
            };
        };

        systemd.timers.unbound-root-hints = {
            wantedBy = [ "timers.target" ];
            timerConfig = {
                OnCalendar = "monthly";
                Persistent = true;
            };
        };

        # Lets X-Monitor read the control socket so its `unbound` plugin can run `unbound-control stats_noreset` with no stored credential.
        users.users."x-monitor-access".extraGroups =
            lib.mkIf config.technet.services.xMonitor.access.enable
                [
                    "unbound"
                ];
        users.users."x-monitor-agent".extraGroups = lib.mkIf config.technet.services.xMonitor.agent.enable [
            "unbound"
        ];
    };
}
