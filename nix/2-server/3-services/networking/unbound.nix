{ pkgs, ... }:
{
    users.users.unbound.uid = 982;
    users.groups.unbound.gid = 979;
    # dig, for X-Monitor's `unbound` plugin to issue a live resolution probe over
    # SSH (services.unbound only installs the server/unbound-control itself,
    # not a general-purpose query client).
    environment.systemPackages = [ pkgs.dnsutils ];

    services.unbound = {
        enable = true;
        stateDir = "/Storage/Services/Unbound";
        # Plain UNIX socket for `unbound-control` (no TLS cert setup, unlike
        # the settings.remote-control route). Access is gated by group
        # membership rather than a shared secret — x-monitor-access is added to
        # the `unbound` group below so X-Monitor's plugin can read stats over
        # SSH without any credential of its own.
        localControlSocketPath = "/run/unbound/unbound.ctl";
        settings = {
            server = {
                # Network
                interface = [
                    "10.100.100.1"
                    "127.0.0.1"
                ];
                port = 5335;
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

    # Lets X-Monitor read the control socket (owned unbound:nogroup, mode 0770-ish
    # per the NixOS module) so its `unbound` plugin can run
    # `unbound-control stats_noreset` with no stored credential. Granted to
    # both transports: the agent runs the command now, and x-monitor-access stays
    # as the SSH fallback.
    users.users."x-monitor-access".extraGroups = [ "unbound" ];
    users.users."x-monitor-agent".extraGroups = [ "unbound" ];
}
