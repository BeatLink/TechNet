# Homepage ###########################################################################################################################################
#
# TechNet start-page dashboard displaying service tiles, live widgets, and host resource telemetry.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.homepage;
    hostLower = lib.toLower config.networking.hostName;

    xAppIcons = pkgs.linkFarm "x-app-icons" (
        map
            (app: {
                name = "${app}.svg";
                path = "${inputs.${app}}/resources/icon.svg";
            })
            [
                "x-tasks"
                "x-fitness"
                "x-budget"
                "x-movies"
                "x-books"
                "x-games"
                "x-pad"
                "x-nix"
                "x-backups"
                "x-monitor"
                "x-stream"
                "x-music"
            ]
    );
in
{
    options.technet.services.homepage = {
        enable = lib.mkEnableOption "Homepage TechNet dashboard";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "dashboard.${hostLower}.technet";
            description = "Primary HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 9610;
            description = "Loopback HTTP port for Homepage.";
        };

        serverAliases = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [
                "${hostLower}.technet"
                "www.${hostLower}.technet"
                hostLower
            ];
            description = "Additional nginx server aliases that route to the dashboard.";
        };
    };

    config = lib.mkIf cfg.enable {
        sops.secrets.homepage_env = {
            sopsFile = "${config.technet.security.sops.path}/homepage.yaml";
        };

        # Widget credentials that already exist as their own secrets, rendered into Homepage's variable names instead of being copied into homepage.yaml.
        sops.templates."homepage-widgets.env".restartUnits = [ "homepage-dashboard.service" ];
        sops.templates."homepage-widgets.env".content = ''
            HOMEPAGE_VAR_TRILIUM_KEY=${config.sops.placeholder.trilium_etapi_token}
            HOMEPAGE_VAR_FRESHRSS_PASS=${config.sops.placeholder.freshrss_api_password}
            HOMEPAGE_VAR_CALIBRE_PASS=${config.sops.placeholder.calibre_web_x_monitor_password}
            HOMEPAGE_VAR_PIHOLE_PASS=${config.sops.placeholder.pihole_web_password}
            HOMEPAGE_VAR_SYNCTHING_KEY=${config.sops.placeholder.syncthing_api_key}
        ''
        + lib.optionalString config.services.x-monitor.enable ''
            HOMEPAGE_VAR_X_MONITOR_TOKEN=${config.sops.placeholder.x_monitor_homepage_token}
        '';

        services.homepage-dashboard = {
            enable = true;
            allowedHosts = "${cfg.domain},www.${hostLower}.technet,${hostLower}.technet";
            listenPort = cfg.port;
            environmentFiles = [
                # homepage_env still carries its own stale TRILIUM key; the template after it re-sets it, and systemd lets the last assignment win.
                config.sops.secrets.homepage_env.path
                config.sops.templates."homepage-widgets.env".path
            ];
            settings = {
                title = "TechNet";
                headerStyle = "boxed";
                fullWidth = true;
                useEqualHeights = true;
                columns = 4;
                disableCollapse = "true";
                hideVersion = true;
                disableUpdateCheck = true;
                layout = [
                    { "Personal" = { }; }
                    { "Comms" = { }; }
                    { "Home and Car" = { }; }
                    { "Fun" = { }; }
                    { "TechNet" = { }; }
                    {
                        "System Info" = {
                            style = "row";
                            columns = 5;
                        };
                    }
                ];
            };
            widgets = [
                {
                    greeting = {
                        text_size = "xl";
                        text = "TechNet";
                    };
                }
                {
                    resources = {
                        label = "System";
                        cpu = true;
                        memory = true;
                        network = true;
                        cputemp = true;
                        tempmin = 0;
                        tempmax = 100;
                        units = "metric";
                        refresh = 3000;
                    };
                }
                {
                    resources = {
                        label = "Storage";
                        disk = [
                            "/"
                            "/boot"
                            "/Storage"
                        ];
                        diskUnits = "bytes";
                        refresh = 3000;
                    };
                }
                {
                    datetime = {
                        text_size = "xl";
                        format = {
                            dateStyle = "short";
                            timeStyle = "short";
                        };
                    };
                }
                {
                    openmeteo = {
                        label = "Jamaica";
                        latitude = "{{HOMEPAGE_VAR_LATITUDE}}";
                        longitude = "{{HOMEPAGE_VAR_LONGITUDE}}";
                        timezone = "America/Jamaica";
                        units = "metric";
                        cache = 5;
                        format = {
                            maximumFractionDigits = 1;
                        };
                    };
                }
            ];
            # Every {{HOMEPAGE_VAR_}} is substituted into this YAML as text, so a value holding a quote breaks the whole file and the dashboard renders no cards at all.
            services = [
                {
                    "Personal" = [
                        {
                            "Trilium" = {
                                icon = "trilium.png";
                                description = "Personal Knowledgebase";
                                href = "https://trilium.heimdall.technet";
                                siteMonitor = "https://trilium.heimdall.technet";
                                statusStyle = "dot";
                                widget = {
                                    type = "trilium";
                                    url = "http://127.0.0.1:8080";
                                    key = "{{HOMEPAGE_VAR_TRILIUM_KEY}}";
                                };
                            };
                        }
                        {
                            "Radicale" = {
                                icon = "radicale.png";
                                description = "Personal Information Manager for Contacts, Calendars, Tasks and more";
                                href = "https://radicale.heimdall.technet";
                                siteMonitor = "https://radicale.heimdall.technet";
                                statusStyle = "dot";
                            };
                        }
                        {
                            "X-Tasks" = {
                                icon = "/x-app-icons/x-tasks.svg";
                                description = "Task Manager and Sync Server";
                                href = "https://tasks.heimdall.technet";
                                siteMonitor = "https://tasks.heimdall.technet/login"; # The root redirects to the login page when signed out
                                statusStyle = "dot";
                            };
                        }
                        {
                            "X-Fitness" = {
                                icon = "/x-app-icons/x-fitness.svg";
                                description = "Workout, Diet and Body Tracker and Sync Server";
                                href = "https://fitness.heimdall.technet";
                                siteMonitor = "https://fitness.heimdall.technet/login"; # The root redirects to the login page when signed out
                                statusStyle = "dot";
                            };
                        }
                        {
                            "X-Budget" = {
                                icon = "/x-app-icons/x-budget.svg";
                                description = "Budgets and Monthly Transactions, and Sync Server";
                                href = "https://budget.heimdall.technet";
                                siteMonitor = "https://budget.heimdall.technet";
                                statusStyle = "dot";
                            };
                        }
                        {
                            "X-Stream" = {
                                icon = "/x-app-icons/x-stream.svg";
                                description = "Private YouTube Client and Sync Server";
                                href = "https://stream.heimdall.technet";
                                siteMonitor = "https://stream.heimdall.technet";
                                statusStyle = "dot";
                            };
                        }
                        {
                            "X-Music" = {
                                icon = "/x-app-icons/x-music.svg";
                                description = "Music Library, Player and Sync Server";
                                href = "https://music.heimdall.technet";
                                siteMonitor = "https://music.heimdall.technet";
                                statusStyle = "dot";
                            };
                        }
                    ];
                }
                {
                    "Comms" = [
                        {
                            "WhatsApp" = {
                                icon = "whatsapp.png";
                                href = "https://web.whatsapp.com/";
                                description = "WhatsApp";
                                siteMonitor = "https://web.whatsapp.com/";
                                statusStyle = "dot";
                            };
                        }
                        {
                            "Discord" = {
                                icon = "discord.png";
                                href = "https://discord.com/app";
                                description = "Discord";
                                siteMonitor = "https://discord.com/app";
                                statusStyle = "dot";
                            };
                        }
                        {
                            "Matrix" = {
                                icon = "matrix.png";
                                href = "https://matrix.heimdall.technet";
                                description = "Matrix";
                                siteMonitor = "https://matrix.heimdall.technet";
                                statusStyle = "dot";
                            };
                        }
                    ];
                }
                {
                    "Home and Car" = [
                        {
                            "Home Assistant" = {
                                icon = "home-assistant.png";
                                description = "Home Automation Manager";
                                href = "https://home-assistant.heimdall.technet";
                                siteMonitor = "https://home-assistant.heimdall.technet";
                                statusStyle = "dot";
                                widget = {
                                    type = "homeassistant";
                                    url = "http://127.0.0.1:8123";
                                    key = "{{HOMEPAGE_VAR_HOMEASSISTANT_KEY}}";
                                };
                            };
                        }
                        {
                            "ESPHome" = {
                                icon = "esphome.png";
                                description = "IoT Management Dashboard";
                                href = "https://esphome.heimdall.technet";
                                siteMonitor = "http://127.0.0.1:6052";
                                statusStyle = "dot";
                                widget = {
                                    type = "esphome";
                                    url = "http://127.0.0.1:6052";
                                    username = "{{HOMEPAGE_VAR_ESPHOME_USER}}";
                                    password = "{{HOMEPAGE_VAR_ESPHOME_PASS}}";
                                    fields = [
                                        "total"
                                        "online"
                                        "offline_alt"
                                    ];
                                };
                            };
                        }
                        {
                            "Frigate" = {
                                icon = "frigate.png";
                                description = "CCTV Management Platform";
                                href = "https://frigate.heimdall.technet";
                                siteMonitor = "http://127.0.0.1:9310";
                                statusStyle = "dot";
                                widget = {
                                    type = "frigate";
                                    url = "http://127.0.0.1:9310";
                                    username = "{{HOMEPAGE_VAR_FRIGATE_USER}}";
                                    password = "{{HOMEPAGE_VAR_FRIGATE_PASS}}";
                                };
                            };
                        }
                        {
                            "Traccar" = {
                                icon = "traccar.png";
                                description = "Vehicle Tracking Server";
                                href = "https://traccar.heimdall.technet";
                                siteMonitor = "https://traccar.heimdall.technet";
                                statusStyle = "dot";
                            };
                        }
                        {
                            "MQTT" = {
                                icon = "mosquitto.png";
                                description = "Message Broker Client";
                                href = "https://mqtt-web.heimdall.technet";
                                siteMonitor = "https://mqtt-web.heimdall.technet";
                                statusStyle = "dot";
                            };
                        }
                    ];
                }
                {
                    "Fun" = [
                        {
                            "Reddit" = {
                                icon = "reddit.png";
                                href = "https://reddit.com/";
                                description = "Reddit";
                                siteMonitor = "https://reddit.com/";
                                statusStyle = "dot";
                            };
                        }
                        {
                            "FreshRSS" = {
                                icon = "freshrss.png";
                                href = "https://freshrss.heimdall.technet";
                                description = "RSS Manager";
                                siteMonitor = "https://freshrss.heimdall.technet";
                                statusStyle = "dot";
                                widget = {
                                    type = "freshrss";
                                    url = "http://freshrss.heimdall.technet"; # nginx's catch-all drops requests to the bare IP with 444, so the vhost name is required
                                    username = "beatlink";
                                    password = "{{HOMEPAGE_VAR_FRESHRSS_PASS}}";
                                };
                            };
                        }
                        {
                            "YouTube" = {
                                icon = "youtube.png";
                                href = "https://youtube.com/";
                                description = "YouTube";
                                siteMonitor = "https://youtube.com/";
                                statusStyle = "dot";
                            };
                        }
                        {
                            "Stremio" = {
                                icon = "stremio.png";
                                href = "https://stremio.heimdall.technet";
                                description = "Media Streaming";
                                siteMonitor = "https://stremio.heimdall.technet";
                                statusStyle = "dot";
                            };
                        }
                        {
                            "Stremio Server" = {
                                icon = "stremio.png";
                                href = "https://stremio-server.heimdall.technet/heartbeat"; # Its root redirects to the web UI, so the heartbeat is the only plain 200 here
                                description = "Stremio Streaming Backend";
                                siteMonitor = "https://stremio-server.heimdall.technet/heartbeat";
                                statusStyle = "dot";
                            };
                        }
                        {
                            "Calibre" = {
                                icon = "calibre.png";
                                href = "https://calibre-web.heimdall.technet";
                                description = "Web UI for Calibre";
                                siteMonitor = "https://calibre-web.heimdall.technet";
                                statusStyle = "dot";
                                widget = {
                                    type = "calibreweb";
                                    url = "http://127.0.0.1:8083";
                                    username = "x-monitor";
                                    password = "{{HOMEPAGE_VAR_CALIBRE_PASS}}";
                                };
                            };
                        }
                        {
                            "X-Movies" = {
                                icon = "/x-app-icons/x-movies.svg";
                                description = "Movie and TV Tracker and Sync Server";
                                href = "https://movies.heimdall.technet";
                                siteMonitor = "https://movies.heimdall.technet"; # The page itself; sign-in happens within it
                                statusStyle = "dot";
                            };
                        }
                        {
                            "X-Books" = {
                                icon = "/x-app-icons/x-books.svg";
                                description = "Book Tracker and Sync Server";
                                href = "https://books.heimdall.technet";
                                siteMonitor = "https://books.heimdall.technet";
                                statusStyle = "dot";
                            };
                        }
                        {
                            "X-Games" = {
                                icon = "/x-app-icons/x-games.svg";
                                description = "Game Tracker and Sync Server";
                                href = "https://games.heimdall.technet";
                                siteMonitor = "https://games.heimdall.technet";
                                statusStyle = "dot";
                            };
                        }
                        {
                            "X-Pad" = {
                                icon = "/x-app-icons/x-pad.svg";
                                description = "Scratchpad and Sync Server";
                                href = "https://pad.heimdall.technet";
                                siteMonitor = "https://pad.heimdall.technet";
                                statusStyle = "dot";
                            };
                        }
                    ];
                }
                {
                    "TechNet" = [
                        {
                            "BlockURL" = {
                                icon = "no.png";
                                href = "https://blockurl.heimdall.technet";
                                description = "URL Content Blocker";
                                siteMonitor = "https://blockurl.heimdall.technet";
                                statusStyle = "dot";
                                widget = {
                                    type = "customapi";
                                    url = "http://127.0.0.1:9001/urls/stats";
                                    headers."X-API-Key" = "{{HOMEPAGE_VAR_BLOCKURL_KEY}}";
                                    mappings = [
                                        {
                                            field = "total_urls";
                                            label = "URLs";
                                            format = "number";
                                        }
                                        {
                                            field = "unique_domains";
                                            label = "Domains";
                                            format = "number";
                                        }
                                    ];
                                };
                            };
                        }
                        {
                            "Pi-Hole" = {
                                icon = "pi-hole.png";
                                href = "https://pi-hole.heimdall.technet";
                                description = "Ad Blocking and DNS Server";
                                siteMonitor = "http://127.0.0.1:9018/login";
                                statusStyle = "dot";
                                widget = {
                                    type = "pihole";
                                    url = "http://127.0.0.1:9018"; # Pi-hole's own webserver ACL allows loopback only
                                    version = 6;
                                    key = "{{HOMEPAGE_VAR_PIHOLE_PASS}}";
                                };
                            };
                        }
                        {
                            "Syncthing" = {
                                icon = "syncthing.png";
                                href = "https://syncthing.heimdall.technet";
                                description = "File Synchronization";
                                siteMonitor = "https://syncthing.heimdall.technet";
                                statusStyle = "dot";
                                widget = {
                                    type = "syncthing";
                                    url = "http://127.0.0.1:8384";
                                    key = "{{HOMEPAGE_VAR_SYNCTHING_KEY}}";
                                };
                            };
                        }
                        {
                            "Syncthing (Odin)" = {
                                icon = "syncthing.png";
                                href = "https://syncthing.odin.technet";
                                description = "File Synchronization on Odin";
                                siteMonitor = "https://syncthing.odin.technet";
                                statusStyle = "dot";
                            };
                        }
                        {
                            "Syncthing (Ragnarok)" = {
                                icon = "syncthing.png";
                                href = "https://syncthing.ragnarok.technet";
                                description = "File Synchronization on Ragnarok";
                                siteMonitor = "https://syncthing.ragnarok.technet";
                                statusStyle = "dot";
                            };
                        }
                        {
                            "QBittorrent" = {
                                icon = "qbittorrent.png";
                                href = "https://qbittorrent.heimdall.technet";
                                description = "Torrent Manager";
                                siteMonitor = "http://127.0.0.1:9050";
                                statusStyle = "dot";
                                widget = {
                                    type = "qbittorrent";
                                    url = "http://127.0.0.1:9050"; # LocalHostAuth is false, so a request from Heimdall itself needs no credential
                                };
                            };
                        }
                        {
                            "Jackett" = {
                                icon = "jackett.png";
                                href = "https://jackett.heimdall.technet";
                                description = "Torrent Indexer Proxy";
                                siteMonitor = "http://127.0.0.1:9117/health";
                                statusStyle = "dot";
                                widget = {
                                    type = "jackett";
                                    url = "http://127.0.0.1:9117"; # No admin password is set, so the widget needs no credential
                                };
                            };
                        }
                        {
                            "Comet" = {
                                icon = "stremio.png";
                                href = "https://comet.heimdall.technet/configure";
                                description = "Stremio Torrent Addon";
                                siteMonitor = "https://comet.heimdall.technet/health";
                                statusStyle = "dot";
                            };
                        }
                        {
                            "Attic" = {
                                icon = "mdi-package-variant-closed";
                                href = "https://attic.heimdall.technet";
                                description = "Nix Binary Cache";
                                siteMonitor = "https://attic.heimdall.technet";
                                statusStyle = "dot";
                            };
                        }
                        {
                            "Atuin" = {
                                icon = "mdi-console-line";
                                href = "https://atuin.heimdall.technet/healthz"; # No web UI on this vhost, so the health endpoint is the only 200
                                description = "Shell History Sync Server";
                                siteMonitor = "https://atuin.heimdall.technet/healthz";
                                statusStyle = "dot";
                            };
                        }
                        {
                            "Atuin Web" = {
                                icon = "mdi-history";
                                href = "https://atuin-web.heimdall.technet";
                                description = "Shell History Browser";
                                siteMonitor = "http://127.0.0.1:9411/healthz";
                                statusStyle = "dot";
                            };
                        }
                        {
                            "X-Nix" = {
                                icon = "/x-app-icons/x-nix.svg";
                                href = "https://nix.heimdall.technet";
                                description = "NixOS Deployment Portal";
                                siteMonitor = "https://nix.heimdall.technet/health";
                                statusStyle = "dot";
                            };
                        }
                        {
                            "X-Backups" = {
                                icon = "/x-app-icons/x-backups.svg";
                                href = "https://backups.heimdall.technet";
                                description = "Borg Backup Manager";
                                siteMonitor = "https://backups.heimdall.technet";
                                statusStyle = "dot";
                            };
                        }
                        {
                            "X-Monitor" = {
                                icon = "/x-app-icons/x-monitor.svg";
                                href = "https://monitor.heimdall.technet";
                                description = "Network and Systems Monitor";
                                siteMonitor = "https://monitor.heimdall.technet";
                                statusStyle = "dot";
                                widget = {
                                    type = "customapi";
                                    url = "http://127.0.0.1:9611/api/summary";
                                    headers.Authorization = "Bearer {{HOMEPAGE_VAR_X_MONITOR_TOKEN}}";
                                    mappings = [
                                        {
                                            field = "total";
                                            label = "Monitors";
                                            format = "number";
                                        }
                                        {
                                            field = "online";
                                            label = "Online";
                                            format = "number";
                                        }
                                        {
                                            field = "unhealthy";
                                            label = "Unhealthy";
                                            format = "number";
                                        }
                                    ];
                                };
                            };
                        }
                    ];
                }
            ];
        };
        systemd.services.homepage-dashboard.environment.HOSTNAME = "127.0.0.1";

        # Homepage reads these once and caches; nothing in the unit depends on them,
        # so a rebuild that only edits this file leaves the old dashboard on screen
        # until the service happens to restart. A tile added here was in
        # /etc/homepage-dashboard/services.yaml immediately and on the page only
        # after a manual restart -- which reads as the rebuild not having worked.
        systemd.services.homepage-dashboard.restartTriggers = [
            config.environment.etc."homepage-dashboard/services.yaml".source
            config.environment.etc."homepage-dashboard/settings.yaml".source
            config.environment.etc."homepage-dashboard/widgets.yaml".source
            config.environment.etc."homepage-dashboard/bookmarks.yaml".source
            config.environment.etc."homepage-dashboard/custom.css".source
            config.environment.etc."homepage-dashboard/custom.js".source
        ];

        technet.services.nginx.vhosts.homepage = lib.mkIf config.technet.services.nginx.enable {
            inherit (cfg) domain port;
        };
        services.nginx.virtualHosts.homepage = lib.mkIf config.technet.services.nginx.enable {
            locations."/x-app-icons/".alias = "${xAppIcons}/";
            inherit (cfg) serverAliases;
        };
    };
}
