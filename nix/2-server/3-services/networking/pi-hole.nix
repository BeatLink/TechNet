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

{
    config,
    pkgs,
    lib,
    ...
}:
{

    # Read by FTL's dnsmasq as an addn-hosts file, wired up in the settings below.
    sops.templates."pihole-ddns-hosts" = {
        content = ''
            192.168.0.2 ${config.sops.placeholder.ddns_hostname}
        '';
        owner = config.services.pihole-ftl.user;
        group = config.services.pihole-ftl.group;
    };

    # Web login --------------------------------------------------------------------------------------------------------------------------------------
    sops.secrets.pihole_web_password = {
        sopsFile = "${config.technet.secrets.path}/pi-hole.yaml";
        group = "x-monitor-credentials"; # Read by the `cat` X-Monitor's pihole plugin runs as the `x-monitor` user
        mode = "0440";
    };

    # FTL hashes this into webserver.api.pwhash at startup and keeps the key read-only, so the password cannot drift from the secret.
    sops.templates."pihole-web-password.env" = {
        content = ''
            FTLCONF_webserver_api_password=${config.sops.placeholder.pihole_web_password}
        '';
        restartUnits = [ "pihole-ftl.service" ];
    };

    systemd.services.pihole-ftl.serviceConfig.EnvironmentFile =
        config.sops.templates."pihole-web-password.env".path;

    nginx-vhosts.pi-hole = {
        domain = "pi-hole.heimdall.technet";
        port = 9018;
    };

    services = {
        # Pi-Hole Web --------------------------------------------------------------------------------------------------------------------------------
        pihole-web = {
            enable = true;
            hostName = "127.0.0.1";
            ports = [ "127.0.0.1:9018" ];
        };

        # Pi-Hole ------------------------------------------------------------------------------------------------------------------------------------
        pihole-ftl = {
            enable = true;
            # The module reads piholePackage.src.src.tag, which pihole 6.6 no longer nests; drop once nixpkgs fixes pihole-ftl.nix
            piholePackage = pkgs.pihole // {
                src = pkgs.pihole.src // {
                    inherit (pkgs.pihole) src;
                };
            };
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
                # A fixed path, not a store path: the setup only ever adds lists, so each edit would leave a stale entry behind.
                {
                    url = "file:///etc/pihole-allowlist.txt";
                    type = "allow";
                    description = "TechNet allowlist";
                }
            ];
            settings = {
                webserver.acl = "-0.0.0.0/0,+127.0.0.1/32";

                dns = {
                    # Stop appending every DNS query to pihole.log. The file had
                    # reached 532MB, and FTL's database already records every
                    # query, so it is worth not making those writes at all.
                    #
                    # This is the key that emits dnsmasq's `log-queries`. A
                    # `log-queries=no` appended via misc.dnsmasq_lines does not
                    # work: pihole writes a bare `log-queries` earlier in the
                    # generated dnsmasq.conf, and the later assignment does not
                    # override it.
                    #
                    # Only the plain-text log is affected. FTL still records
                    # queries in its own database, so the dashboard, per-client
                    # stats and the query log UI keep working, and privacylevel
                    # stays 0.
                    queryLogging = false;

                    upstreams = [
                        "127.0.0.1#5335"
                        "1.1.1.1" # Fallback to resolve NTP if Unbound fails due to inaccurate system time
                    ];
                    # A host with both a LAN and a WireGuard address answers with the one on the subnet the query arrived from (localise-queries).
                    hosts = [
                        "192.168.0.2   heimdall.technet"
                        "10.100.100.1  heimdall.technet"
                        "192.168.0.3   odin.technet"
                        "10.100.100.2  odin.technet"
                        "10.100.100.3  hela.technet"
                        "192.168.0.5   thor.technet"
                        "10.100.100.4  thor.technet"
                        "192.168.0.6   thorx.technet"
                        "10.100.100.5  thorx.technet"
                        "192.168.0.7   ragnarok.technet"
                        "10.100.100.6  ragnarok.technet"
                        "10.100.100.18 socket-ragnarok.technet"

                        "162.159.200.1 time.cloudflare.com" # Static IP to break the DNS/NTP circular dependency
                    ];
                    # Services Odin and Ragnarok serve themselves (technet.vhosts); every Heimdall name is generated from nginx-vhosts.
                    cnameRecords = [
                        "activitywatch.odin.technet,odin.technet"
                        "syncthing.odin.technet,odin.technet"
                        "trilium.odin.technet,odin.technet"
                        "ir-blaster.ragnarok.technet,ragnarok.technet"
                        "ir-learn.ragnarok.technet,ragnarok.technet"
                        "syncthing.ragnarok.technet,ragnarok.technet"
                    ];
                    domain = {
                        name = "technet";
                        local = "true";
                    };
                    rateLimit = {
                        count = 10000;
                        interval = 60;
                    };
                };
                dhcp = {
                    active = true;
                    start = "192.168.0.50";
                    end = "192.168.0.254";
                    router = "192.168.0.1";
                    netmask = "255.255.255.0";
                    leaseTime = "1d";
                    rapidCommit = false;
                    logging = true;
                    # Reservations follow the WireGuard peer order below the dynamic range; .4 is held for Hela and .13 and .16 for devices not yet seen.
                    hosts = [
                        "02:ba:38:78:9f:56,192.168.0.5,thor"
                        "9c:39:28:8b:59:16,192.168.0.6,thorx"
                        "a8:1e:84:32:4d:ca,192.168.0.7,ragnarok"
                        "8c:ce:4e:4d:6e:44,192.168.0.8,light-bedroom"
                        "80:64:6f:9e:2d:91,192.168.0.9,light-kitchen"
                        "8c:ce:4e:4d:6d:9b,192.168.0.10,light-bathroom"
                        "8c:ce:4e:4d:6e:7f,192.168.0.11,light-bedroom-desk"
                        "80:64:6f:9e:31:00,192.168.0.12,light-outside"
                        "e0:98:06:f9:a8:91,192.168.0.14,ir-fan"
                        "80:64:6f:9d:94:d7,192.168.0.15,socket-fan"
                        "80:64:6f:9b:d0:21,192.168.0.17,sensor-bathroom"
                        "80:64:6f:9b:cd:0e,192.168.0.18,sensor-bedroom"
                    ];
                };
                # The home connection's dynamic-DNS name is pinned to its LAN address so internal clients never route out to the internet and back for it.
                # The name is a secret, so it arrives as an extra hosts file rendered by sops rather than as a `dns.hosts` entry baked into the store.
                misc.dnsmasq_lines = [
                    "addn-hosts=${config.sops.templates."pihole-ddns-hosts".path}"
                    # Heimdall's Wi-Fi sits on the same LAN as lan0, so answering DHCP there too sends every client a second offer.
                    "no-dhcp-interface=wl*"
                    # ESPHome's WireGuard re-resolves its endpoint every attempt and never connects while local answers carry dnsmasq's default TTL of 0.
                    "local-ttl=60"
                ];

                database.maxDBdays = 7; # Every query row is scanned at startup, and 90 days of them held FTL's API for 20 s.
            };
        };

    };

    # The root SSD, not the data pool: FTL fsyncs its databases, and behind the SMR mirror's minutes-long txg syncs it hung in zil_commit and took
    # DNS and DHCP down for every host. Everything here is rebuilt from this file or is query history that is fine to lose.
    environment.persistence."/persistent".directories = [
        {
            directory = config.services.pihole-ftl.configDirectory;
            user = "pihole";
            group = "pihole";
            mode = "0700";
        }
        {
            directory = config.services.pihole-ftl.stateDirectory;
            user = "pihole";
            group = "pihole";
            mode = "0700";
        }
    ];

    systemd.services.pihole = {
        after = [ "unbound.service" ];
        requires = [ "unbound.service" ];
    };

    # Setup ordering ---------------------------------------------------------------------------------------------------------------------------------
    # Stays active after it exits, so a switch that changes the list set restarts it and registers the new lists.
    systemd.services.pihole-ftl-setup.serviceConfig.RemainAfterExit = true;

    # FTL serves the API before the gravity database is open, so the setup's list registration is gated on the lists endpoint returning data.
    systemd.services.pihole-ftl-setup.serviceConfig.ExecStartPre = lib.getExe (
        pkgs.writeShellApplication {
            name = "pihole-wait-for-gravity";
            runtimeInputs = [
                pkgs.coreutils
                pkgs.gnugrep
                config.services.pihole-ftl.piholePackage
            ];
            text = ''
                for _ in $(seq 120); do
                    if pihole api lists 2>/dev/null | grep -q '"lists"'; then
                        exit 0
                    fi
                    sleep 1
                done
                echo "gravity database still unavailable after 120s" >&2
                exit 1
            '';
        }
    );

    # Gravity refresh --------------------------------------------------------------------------------------------------------------------------------
    # The setup service builds gravity only when the database is missing, so without this the blocklists are never refreshed again.
    systemd.services.pihole-gravity = {
        description = "Pi-hole gravity refresh";
        after = [
            "network-online.target"
            "pihole-ftl.service"
        ];
        wants = [ "network-online.target" ];
        serviceConfig = {
            Type = "oneshot";
            User = config.services.pihole-ftl.user;
            Group = config.services.pihole-ftl.group;
            ExecStart = lib.getExe (
                pkgs.writeShellApplication {
                    name = "pihole-gravity-refresh";
                    runtimeInputs = [
                        pkgs.systemd
                        config.services.pihole-ftl.piholePackage
                    ];
                    text = ''
                        pihole -g
                        # Swapping the database leaves FTL on the old inode until it is signalled.
                        ${lib.getExe' pkgs.procps "kill"} -s SIGRTMIN "$(systemctl show --property MainPID --value pihole-ftl.service)"
                    '';
                }
            );
            NoNewPrivileges = true;
            PrivateTmp = true;
            PrivateDevices = true;
            DevicePolicy = "closed";
            ProtectSystem = "strict";
            ProtectHome = "read-only";
            ProtectControlGroups = true;
            ProtectKernelModules = true;
            ProtectKernelTunables = true;
            ReadWritePaths = [
                config.services.pihole-ftl.configDirectory
                config.services.pihole-ftl.stateDirectory
                config.services.pihole-ftl.logDirectory
            ];
            RestrictAddressFamilies = "AF_UNIX AF_INET AF_INET6 AF_NETLINK";
            RestrictNamespaces = true;
            RestrictRealtime = true;
            RestrictSUIDSGID = true;
            MemoryDenyWriteExecute = true;
            LockPersonality = true;
        };
    };

    # Allowlist --------------------------------------------------------------------------------------------------------------------------------------
    # Exact domains the blocklists catch but that sites in use depend on, one per line.
    environment.etc."pihole-allowlist.txt".text = ''
        # Ecwid's storefront script, blocked by hagezi Ultimate, without which Ecwid shops such as Electro World show no catalogue
        app.ecwid.com
    '';

    # Rebuilds gravity on the deploy that changes the allowlist, rather than at the next Sunday refresh.
    systemd.services.pihole-allowlist = {
        description = "Rebuild Pi-hole gravity when the allowlist changes";
        after = [ "pihole-ftl-setup.service" ]; # The setup registers the list, so gravity must run after it
        wantedBy = [ "multi-user.target" ];
        restartTriggers = [ config.environment.etc."pihole-allowlist.txt".source ];
        serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = lib.getExe (
                pkgs.writeShellApplication {
                    name = "pihole-allowlist-apply";
                    runtimeInputs = [
                        pkgs.coreutils
                        pkgs.systemd
                    ];
                    text = ''
                        stamp="${config.services.pihole-ftl.stateDirectory}/allowlist.sha256"
                        current="$(sha256sum /etc/pihole-allowlist.txt | cut -d' ' -f1)"
                        if [ -f "$stamp" ] && [ "$(cat "$stamp")" = "$current" ]; then
                            exit 0
                        fi
                        systemctl start pihole-gravity.service
                        echo "$current" > "$stamp"
                    '';
                }
            );
        };
    };

    systemd.timers.pihole-gravity = {
        description = "Pi-hole gravity refresh";
        wantedBy = [ "timers.target" ];
        timerConfig = {
            OnCalendar = "Sun 03:00";
            RandomizedDelaySec = "45m";
            Persistent = true;
            Unit = "pihole-gravity.service";
        };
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
    # Nice and the high CPUWeight cover scheduling; best-effort/0 is the top of
    # the normal I/O class, so these still jump ahead of the idle-class backup
    # and the deprioritised sync without leaving the normal scheduling classes.
    #
    # Deliberately NOT IOSchedulingClass=realtime: FTL stopped answering queries
    # under it, leaving a 4800-deep backlog on the :53 socket while unbound
    # behind it still resolved fine. Realtime I/O is not a "more important"
    # best-effort -- it lets a process monopolise the device, and FTL's own
    # threads starved each other. Best-effort/0 gives the priority without that.
    systemd.services.pihole-ftl.serviceConfig = {
        Nice = -10;
        CPUWeight = 2000;
        IOWeight = 1000;
        IOSchedulingClass = "best-effort";
        IOSchedulingPriority = 0;
    };

    systemd.services.unbound.serviceConfig = {
        Nice = -10;
        CPUWeight = 2000;
        IOWeight = 1000;
        IOSchedulingClass = "best-effort";
        IOSchedulingPriority = 0;
    };

    # FTL serves NTP as well as DNS and DHCP, and advertises itself as the time
    # server in its DHCP leases -- but the module opens only 53 and 67, so every
    # client that took that lease was pointed at a port the firewall dropped.
    # Clients then sat at NTPSynchronized=no indefinitely: systemd-timesyncd only
    # falls back to its FallbackNTP list when no server is configured at all, and
    # a configured-but-silent one is never given up on.
    #
    # Ragnarok was 10 years behind because of this, which broke TLS to the binary
    # cache: certificates read as "not yet valid".
    networking.firewall.allowedUDPPorts = [ 123 ];
}
