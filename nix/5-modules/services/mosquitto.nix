# Mosquitto ##########################################################################################################################################
#
# Loopback MQTT broker for home automation and host telemetry, with optional nginx TLS remote access and an MQTTX web client over websockets.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.mosquitto;
    hostLower = lib.toLower config.networking.hostName;

    # Browser build of MQTTX (static Vue app), patched to point at this host's websocket endpoint by default.
    webClient = pkgs.stdenv.mkDerivation (finalAttrs: {
        pname = "mqttx-web";
        version = "1.12.1";

        src = pkgs.fetchFromGitHub {
            owner = "emqx";
            repo = "MQTTX";
            tag = "v${finalAttrs.version}";
            hash = "sha256-aUxhCUx89Qrqkv0zvgMZhC6SUQlxFoJs2elYtUlMio4=";
        };

        yarnOfflineCache = pkgs.fetchYarnDeps {
            yarnLock = "${finalAttrs.src}/web/yarn.lock";
            hash = "sha256-rbZtlx6k0dnyACzRMsLABjr/22DYzse2pJ0l+GdjILE=";
        };

        nativeBuildInputs = [
            pkgs.nodejs
            pkgs.yarnConfigHook
        ];

        # Every substitution uses --replace-fail so an upstream change fails the build instead of shipping defaults pointing at broker.emqx.io.
        postPatch = ''
            substituteInPlace web/.env \
                --replace-fail 'VUE_APP_DEFAULT_HOST=broker.emqx.io' \
                               'VUE_APP_DEFAULT_HOST=${cfg.webUi.domain}' \
                --replace-fail 'VUE_APP_PAGE_TITLE=Easy-to-Use Online MQTT Client | Try Now' \
                               'VUE_APP_PAGE_TITLE=TechNet MQTT'

            substituteInPlace web/src/utils/mqttUtils.ts \
                --replace-fail "protocol: process.env.VUE_APP_IS_ONLINE_ENV === 'true' ? 'wss' : 'ws'," \
                               "protocol: 'wss'," \
                --replace-fail "port: process.env.VUE_APP_IS_ONLINE_ENV === 'true' ? 8084 : 8083," \
                               "port: 443," \
                --replace-fail "ssl: false," \
                               "ssl: true,"
        '';

        preConfigure = ''
            cd web
        '';

        # Not yarnBuildHook: the build needs --ignore-engines, the same reason nixpkgs' mqttx-cli spells its build phase out by hand.
        buildPhase = ''
            runHook preBuild
            yarn --offline --ignore-engines build
            runHook postBuild
        '';

        installPhase = ''
            runHook preInstall
            mkdir -p $out
            cp -r dist/. $out/
            runHook postInstall
        '';

        meta = {
            description = "Browser-based MQTT 5.0 client, the web build of MQTTX";
            homepage = "https://mqttx.app/web";
            license = lib.licenses.asl20;
            platforms = lib.platforms.all;
        };
    });
in
{
    options.technet.services.mosquitto = {
        enable = lib.mkEnableOption "Mosquitto MQTT broker";

        port = lib.mkOption {
            type = lib.types.port;
            default = 1883;
            description = "Loopback TCP port for the MQTT broker.";
        };

        remoteAccess = {
            enable = lib.mkEnableOption "TLS-terminated MQTT remote access through nginx stream proxy";

            domain = lib.mkOption {
                type = lib.types.str;
                default = "mqtt.${hostLower}.technet";
                description = "DNS hostname for TLS MQTT clients.";
            };

            port = lib.mkOption {
                type = lib.types.port;
                default = 8883;
                description = "TLS TCP port exposed on LAN and WireGuard.";
            };
        };

        webUi = {
            enable = lib.mkEnableOption "MQTTX browser client and read-only websockets listener";

            domain = lib.mkOption {
                type = lib.types.str;
                default = "mqtt-web.${hostLower}.technet";
                description = "HTTPS hostname for the MQTTX web client.";
            };

            port = lib.mkOption {
                type = lib.types.port;
                default = 9320;
                description = "Loopback port for the Mosquitto websockets listener.";
            };
        };
    };

    config = lib.mkIf cfg.enable (
        lib.mkMerge [

            # Broker #################################################################################################################################
            {
                # X-Monitor and LNXlink get plaintext passwords rather than hashes because the same value has to be handed to the client as well.
                sops.secrets.mosquitto_x_monitor_password = {
                    sopsFile = "${config.technet.security.sops.path}/mosquitto.yaml";
                    group = "x-monitor-credentials"; # Read by whichever X-Monitor transport runs the `cat` — the agent today, x-monitor-access as fallback
                    mode = "0440";
                };

                sops.secrets.mosquitto_homeassistant_password_hash = {
                    sopsFile = "${config.technet.security.sops.path}/mosquitto.yaml";
                    key = "homeassistant_password_hash";
                };
                sops.secrets.mosquitto_frigate_password_hash = {
                    sopsFile = "${config.technet.security.sops.path}/mosquitto.yaml";
                    key = "frigate_password_hash";
                };

                sops.secrets.mosquitto_lnxlink_heimdall_password = {
                    sopsFile = "${config.technet.security.sops.path}/lnxlink.yaml";
                    key = "heimdall_password";
                };
                sops.secrets.mosquitto_lnxlink_odin_password = {
                    sopsFile = "${config.technet.security.sops.path}/lnxlink.yaml";
                    key = "odin_password";
                };

                environment.systemPackages = [
                    pkgs.mosquitto # mosquitto_sub / mosquitto_pub
                    pkgs.mqttui # live topic tree in a terminal, for when the browser is not to hand
                ];

                services.mosquitto = {
                    enable = true;
                    listeners = [
                        {
                            address = "127.0.0.1";
                            inherit (cfg) port;
                            users = {
                                # Home Assistant's own side of this connection lives in .storage under /Storage/Services/Home-Assistant/config.
                                homeassistant = {
                                    acl = [
                                        "readwrite homeassistant/#"
                                        "readwrite frigate/#"
                                        "readwrite lnxlink/#"
                                    ];
                                    hashedPasswordFile = config.sops.secrets.mosquitto_homeassistant_password_hash.path;
                                };
                                frigate = {
                                    acl = [ "readwrite frigate/#" ];
                                    hashedPasswordFile = config.sops.secrets.mosquitto_frigate_password_hash.path;
                                };

                                x-monitor = {
                                    acl = [
                                        "readwrite x-monitor/probe/#"
                                        "read frigate/available"
                                    ];
                                    passwordFile = config.sops.secrets.mosquitto_x_monitor_password.path;
                                };

                                # LNXlink lowercases its own topic prefix, so the ACLs are lnxlink/<clientid> even though clientId is capitalised.
                                lnxlink-heimdall = {
                                    acl = [
                                        "readwrite lnxlink/heimdall/#"
                                        "readwrite homeassistant/+/lnxlink/#"
                                    ];
                                    passwordFile = config.sops.secrets.mosquitto_lnxlink_heimdall_password.path;
                                };
                                lnxlink-odin = {
                                    acl = [
                                        "readwrite lnxlink/odin/#"
                                        "readwrite homeassistant/+/lnxlink/#"
                                    ];
                                    passwordFile = config.sops.secrets.mosquitto_lnxlink_odin_password.path;
                                };
                            };
                        }
                    ];
                };
            }

            # Remote Access ##########################################################################################################################
            (lib.mkIf cfg.remoteAccess.enable {
                networking.firewall.interfaces.lan0.allowedTCPPorts = [ cfg.remoteAccess.port ];

                services.nginx.streamConfig = lib.mkIf config.technet.services.nginx.enable ''
                    server {
                        listen ${toString cfg.remoteAccess.port} ssl;
                        ssl_certificate ${config.technet.services.nginx.certificate};
                        ssl_certificate_key ${config.sops.secrets.https_certificate_key.path};
                        proxy_pass 127.0.0.1:${toString cfg.port};
                    }
                '';

                # Stream servers are not managed by technet.services.nginx.vhosts, so the CNAME is declared directly.
                services.pihole-ftl.settings.dns.cnameRecords = lib.mkIf config.technet.services.piHole.enable [
                    "${cfg.remoteAccess.domain},${hostLower}.technet"
                ];
            })

            # Web UI #################################################################################################################################
            (lib.mkIf cfg.webUi.enable {
                # Typed into the browser by hand rather than held by a daemon, so this is a password and not a hash.
                sops.secrets.mosquitto_webui_password = {
                    sopsFile = "${config.technet.security.sops.path}/mosquitto.yaml";
                    key = "webui_password";
                };

                # A separate listener enforces per_listener_settings true so the read-only browser account is isolated from 1883 accounts.
                services.mosquitto.listeners = [
                    {
                        address = "127.0.0.1";
                        inherit (cfg.webUi) port;
                        settings.protocol = "websockets";
                        users.webui = {
                            acl = [
                                "read #"
                                "read $SYS/#" # `#` does not cover $SYS, where broker health metrics live
                            ];
                            passwordFile = config.sops.secrets.mosquitto_webui_password.path;
                        };
                    }
                ];

                technet.services.nginx.vhosts.mqtt-web = lib.mkIf config.technet.services.nginx.enable {
                    inherit (cfg.webUi) domain port;
                    extraConfig = {
                        root = "${webClient}";
                        # Replaces the generated `/` proxy so `/` serves static files and `/mqtt` carries the websocket.
                        locations = {
                            "/" = {
                                index = "index.html";
                                tryFiles = "$uri $uri/ /index.html";
                            };
                            "/mqtt" = {
                                proxyPass = "http://127.0.0.1:${toString cfg.webUi.port}";
                                proxyWebsockets = true;
                                recommendedProxySettings = true;
                                # An idle MQTT connection sends nothing between keepalives, and nginx closes a proxied socket after 60s by default.
                                extraConfig = "proxy_read_timeout 1h;";
                            };
                        };
                    };
                };
            })
        ]
    );
}
