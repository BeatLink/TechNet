# Pi-Hole
#
# Pi-Hole acts as an ad-blocking system for the TechNet. More importantly, it also acts as the DNS server for all services and hosts
# in the TechNet, allowing them to be accessed via the .technet domain
#
# Links:
#     - https://github.com/pi-hole/pi-hole/
#     - https://docs.pi-hole.net/
#
# Device List
#     - Heimdall - heimdall.technet
#     - Odin - odin.technet
#     - Hela - hela.technet
#     - Thor - thor.technet
#     - ThorX - thorx.technet
#     - Ragnarok - ragnarok.technet
#

{ ... }:
{

    nginx-vhosts.pi-hole = {
        domain = "pi-hole.heimdall.technet";
        port = 9018;
    };

    services = {
        # Pi-Hole Web ---------------------------------------------------------------------------------------------------------------------------
        pihole-web = {
            enable = true;
            hostName = "127.0.0.1";
            ports = [ "9018" ];
        };

        # Pi-Hole --------------------------------------------------------------------------------------------------------------------------------
        pihole-ftl = {
            enable = true;
            openFirewallDNS = true;
            openFirewallDHCP = true;
            lists = [
                {
                    url = "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts";
                    description = "default blocklist";
                }
                {
                    url = "https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/ultimate.txt";
                    description = "hagezi ultimate blocklist";
                }
                {
                    url = "https://raw.githubusercontent.com/PolishFiltersTeam/KADhosts/master/KADhosts.txt";
                    description = "KADhosts";
                }
                {
                    url = "https://raw.githubusercontent.com/FadeMind/hosts.extras/master/add.Spam/hosts";
                    description = "FadeMind spam";
                }
                {
                    url = "https://v.firebog.net/hosts/static/w3kbl.txt";
                    description = "Firebog suspicious";
                }
                {
                    url = "https://v.firebog.net/hosts/Prigent-Crypto.txt";
                    description = "Firebog crypto-mining/ransomware";
                }
                {
                    url = "https://phishing.army/download/phishing_army_blocklist_extended.txt";
                    description = "Phishing Army extended blocklist";
                }
                {
                    url = "https://urlhaus.abuse.ch/downloads/hostfile/";
                    description = "URLhaus malware distribution";
                }
                {
                    url = "https://gitlab.com/quidsup/notrack-blocklists/raw/master/notrack-malware.txt";
                    description = "NoTrack malware";
                }
                {
                    url = "https://raw.githubusercontent.com/AssoEchap/stalkerware-indicators/master/generated/hosts";
                    description = "Stalkerware indicators";
                }
                {
                    url = "https://raw.githubusercontent.com/DandelionSprout/adfilt/master/Alternate%20versions%20Anti-Malware%20List/AntiMalwareHosts.txt";
                    description = "DandelionSprout anti-malware";
                }
            ];
            settings = {
                dns = {
                    upstreams = [
                        "127.0.0.1#5335"
                        "1.1.1.1" # Fallback to resolve NTP if Unbound fails due to inaccurate system time
                    ];
                    hosts = [
                        "10.100.100.1  heimdall.technet"
                        "10.100.100.2  odin.technet"
                        "10.100.100.3  hela.technet"
                        "10.100.100.4  thor.technet"
                        "10.100.100.5  thorx.technet"
                        "10.100.100.6  ragnarok.technet"
                        "10.100.100.18 socket-ragnarok.technet"
                        "192.168.0.2 dynamic-dns.example.com"
                        "162.159.200.1 time.cloudflare.com" # Static IP to break the DNS/NTP circular dependency
                    ];
                    cnameRecords = [
                        "trilium-sysadmin.heimdall.technet,heimdall.technet"
                    ];
                    domain = {
                        name = "lan";
                        local = "true";
                    };
                    rateLimit = {
                        count = 10000;
                        interval = 60;
                    };
                };
                dhcp = {
                    active = true;
                    start = "192.168.0.10";
                    end = "192.168.0.254";
                    router = "192.168.0.1";
                    netmask = "255.255.255.0";
                    leaseTime = "1d";
                    rapidCommit = false;
                    logging = true;
                };
            };
            stateDirectory = "/Storage/Services/PiHole/state";
            logDirectory = "/Storage/Services/PiHole/logs";
        };

    };

    systemd.tmpfiles.rules = [
        # Ensure the persistent storage is owned by pihole
        "d /Storage/Services/PiHole 0750 pihole pihole - -"
        "Z /Storage/Services/PiHole 0750 pihole pihole - -"
        "f /etc/pihole/versions 0644 pihole pihole - -"
    ];

    environment.persistence."/Storage/Services/PiHole".directories = [
        {
            directory = "/etc/pihole";
            user = "pihole";
            group = "pihole";
            mode = "0755";
        }
    ];

    systemd.services.pihole = {
        after = [ "unbound.service" ];
        requires = [ "unbound.service" ];
    };

    # DNS is on the critical path for every other machine on the network: when
    # the pool is busy, a stalled lookup does not just slow the server down, it
    # looks like the internet is broken everywhere. So FTL and the resolver it
    # forwards to are the one pair that should preempt the backup and sync jobs
    # deprioritised elsewhere, rather than queue behind them.
    #
    # Prioritising FTL alone would only move the bottleneck: pihole forwards to
    # unbound, so a starved unbound stalls FTL just the same. Both get the same
    # treatment.
    #
    # Nice=-10 and the high CPUWeight cover scheduling; realtime I/O class is
    # what matters most here, since these are small latency-critical reads
    # (gravity lookups, cache and log writes) that must not sit behind a backup's
    # queued I/O. Priority 2 rather than 0 leaves headroom above them if
    # something ever needs it more.
    systemd.services.pihole-ftl.serviceConfig = {
        Nice = -10;
        CPUWeight = 2000;
        IOWeight = 1000;
        IOSchedulingClass = "realtime";
        IOSchedulingPriority = 2;
    };

    systemd.services.unbound.serviceConfig = {
        Nice = -10;
        CPUWeight = 2000;
        IOWeight = 1000;
        IOSchedulingClass = "realtime";
        IOSchedulingPriority = 2;
    };
}
