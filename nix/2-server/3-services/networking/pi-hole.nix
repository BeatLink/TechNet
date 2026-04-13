# Pi-Hole
#
# Pi-Hole acts as an ad-blocking system for the TechNet. More importantly, it also acts as the DNS server for all docker services and hosts
# in the TechNet, allowing them to be accessed via the .technet domain
#
# More info at https://github.com/pi-hole/docker-pi-hole/ and https://docs.pi-hole.net/
#
# Links:
#     - https://github.com/pi-hole/pi-hole/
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
    inputs,
    pkgs,
    ...
}:
let
    db = "${config.services.pihole-ftl.stateDirectory}/gravity.db";
    lists = [
        {
            url = "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts";
            comment = "default blocklist";
        }
        {
            url = "https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/pro.txt";
            comment = "hagezi blocklist";
        }
        {
            url = "https://raw.githubusercontent.com/PolishFiltersTeam/KADhosts/master/KADhosts.txt";
            comment = "KADhosts";
        }
        {
            url = "https://raw.githubusercontent.com/FadeMind/hosts.extras/master/add.Spam/hosts";
            comment = "FadeMind spam";
        }
        {
            url = "https://v.firebog.net/hosts/static/w3kbl.txt";
            comment = "Firebog suspicious";
        }
    ];

    addListsScript = pkgs.writeShellScript "pihole-add-lists" ''
        set -euo pipefail

        ${pkgs.lib.concatMapStrings (list: ''
            echo "Adding list: ${list.url}"
            ${pkgs.sqlite}/bin/sqlite3 "${db}" \
              "INSERT OR IGNORE INTO adlist (address, enabled, comment) \
               VALUES ('${list.url}', 1, '${list.comment}');"
        '') lists}

        echo "Updating gravity..."
        ${pkgs.pihole}/bin/pihole updateGravity
    '';
in
{

    systemd.services.pihole-add-lists = {
        description = "Add Pi-hole blocklists via API";
        after = [ "pihole-ftl.service" ];
        wantedBy = [ "pihole-ftl.service" ];
        serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = addListsScript;
            User = "pihole";
        };
    };

    # Credentials ------------------------------------------------------------------------------------------------------------------------------
    sops.secrets.pihole_env.sopsFile = "${inputs.self}/secrets/2-server/pi-hole.yaml";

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
            /*
              lists = [
                  {
                      url = "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts";
                      enabled = true;
                      description = "default blocklist";
                  }
                  {
                      url = "https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/pro.txt";
                      enabled = true;
                      description = "hagezi blocklist";
                  }
                  {
                      url = "https://raw.githubusercontent.com/PolishFiltersTeam/KADhosts/master/KADhosts.txt";
                      enabled = true;
                      description = "KADhosts - Polish malware/spam domains";
                  }
                  {
                      url = "https://raw.githubusercontent.com/FadeMind/hosts.extras/master/add.Spam/hosts";
                      enabled = true;
                      description = "FadeMind - spam hosts";
                  }
                  {
                      url = "https://v.firebog.net/hosts/static/w3kbl.txt";
                      enabled = true;
                      description = "Firebog - suspicious domains";
                  }
              ];
            */
            settings = {
                dns = {
                    upstreams = [
                        "127.0.0.1#5335"
                    ];
                    hosts = [
                        "10.100.100.1  heimdall.technet"
                        "10.100.100.2  odin.technet"
                        "10.100.100.3  hela.technet"
                        "10.100.100.4  thor.technet"
                        "10.100.100.5  thorx.technet"
                        "10.100.100.6  ragnarok.technet"
                        "192.168.0.2 dynamic-dns.example.com"
                    ];
                    cnameRecords = [
                        "calibre-web.heimdall.technet,heimdall.technet"
                        "openbooks.heimdall.technet,heimdall.technet"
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
                    rapidCommit = true;
                    logging = true;
                };
            };
            stateDirectory = "/Storage/Services/PiHole/state";
            logDirectory = "/Storage/Services/PiHole/logs";
        };

        # Pi-Hole Prometheus -----------------------------------------------------------------------------------------------------------------------
        prometheus.exporters.pihole = {
            enable = true;
            listenAddress = "127.0.0.1";
            port = 9019;
            piholeHostname = "127.0.0.1";
            piholePort = 9018;
            protocol = "http";
        };
    };

    /*
      nixpkgs.overlays = [
          (final: prev: {
              pihole-ftl = prev.pihole-ftl.overrideAttrs (old: {
                  patches = (old.patches or [ ]) ++ [ ./pihole-ftl-lists-fix.patch ];
              });
          })
      ];
    */

    systemd.tmpfiles.rules = [
        # Type Path Mode User Group Age Argument
        "f /etc/pihole/versions 0644 pihole pihole - -"
    ];

    systemd.services.prometheus-pihole-exporter = {
        serviceConfig = {
            EnvironmentFile = config.sops.secrets.pihole_env.path;
        };
    };

    systemd.services.pihole = {
        after = [ "unbound.service" ];
        requires = [ "unbound.service" ];
    };

    virtualisation.arion.projects.pihole = {
        serviceName = "pihole2";
        settings = {
            services = {
                pihole.service = {
                    image = "pihole/pihole:latest";
                    container_name = "pihole";
                    restart = "always";
                    volumes = [
                        "/Storage/Services/PiHole/etc-pihole:/etc/pihole"
                        "/Storage/Services/PiHole/etc-dnsmasq.d:/etc/dnsmasq.d"
                    ];
                    env_file = [
                        config.sops.secrets.pihole_env.path
                    ];
                    capabilities = {
                        SYS_NICE = true;
                        SYS_TIME = true;
                    };
                    environment = {
                        "TZ" = "America/Jamaica";
                        "WEB_PORT" = "80";
                    };
                    expose = [
                        "80"
                    ];
                    ports = [
                        "127.0.0.1:9998:53/tcp"
                        "127.0.0.1:9986:53/udp"
                        "192.168.0.2:9986:53/tcp"
                        "192.168.0.2:9986:53/udp"
                        "10.100.100.1:9986:53/tcp"
                        "10.100.100.1:9986:53/udp"
                        "89:443/tcp"
                    ];
                    networks = [
                        "nginx-proxy-manager_public"
                    ];
                };
            };
            networks = {
                nginx-proxy-manager_public = {
                    external = true;
                };
            };
        };
    };
}
