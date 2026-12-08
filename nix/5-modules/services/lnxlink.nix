# LNXlink ############################################################################################################################################
#
# Publishes host telemetry and power controls into Home Assistant over MQTT, either as a headless system service or a desktop user service.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.lnxlink;
    hostLower = lib.toLower config.networking.hostName;
    passwordPlaceholder =
        if cfg.mqtt.passwordSecret != null then
            config.sops.placeholder.${cfg.mqtt.passwordSecret}
        else
            config.sops.placeholder.lnxlink_mqtt_password;

    settings = {
        mqtt = {
            inherit (cfg.mqtt) server port;
            prefix = "lnxlink";
            clientId = config.networking.hostName;
            discovery.enabled = true;
        }
        // lib.optionalAttrs cfg.mqtt.tls {
            auth.tls = true;
        };

        update_interval = cfg.updateInterval;

        # restful serves an unauthenticated HTTP API on 0.0.0.0:8112 and beacondb uploads nearby APs to a public geolocation service.
        exclude = lib.sort builtins.lessThan (
            lib.unique (
                [
                    "beacondb"
                    "restful"
                ]
                ++ cfg.exclude
            )
        );
    };
in
{
    imports = [ inputs.lnxlink.nixosModules.default ];

    options.technet.services.lnxlink = {
        enable = lib.mkEnableOption "LNXlink Home Assistant MQTT bridge";

        mode = lib.mkOption {
            type = lib.types.enum [
                "system"
                "user"
            ];
            default = "system";
            description = "Run as a headless root system service or as beatlink's Home Manager user service.";
        };

        mqtt = {
            server = lib.mkOption {
                type = lib.types.str;
                default = "127.0.0.1";
                description = "MQTT broker hostname.";
            };

            port = lib.mkOption {
                type = lib.types.port;
                default = 1883;
                description = "MQTT broker port.";
            };

            tls = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Use TLS when connecting to the MQTT broker.";
            };

            user = lib.mkOption {
                type = lib.types.str;
                default = "lnxlink-${hostLower}";
                description = "MQTT broker username.";
            };

            passwordSecret = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = "Existing sops secret name holding the MQTT password; when null, declares lnxlink_mqtt_password from lnxlink.yaml.";
            };
        };

        updateInterval = lib.mkOption {
            type = lib.types.int;
            default = 30;
            description = "Telemetry polling interval in seconds.";
        };

        exclude = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "Additional LNXlink modules to exclude (beacondb and restful are always excluded).";
        };
    };

    config = lib.mkIf cfg.enable (
        lib.mkMerge [
            (lib.mkIf (cfg.mode == "system") {
                technet.filesystems.storage.dependents = [ "lnxlink" ];
            })

            # Credentials ############################################################################################################################
            {
                sops.secrets.lnxlink_mqtt_password = lib.mkIf (cfg.mqtt.passwordSecret == null) {
                    sopsFile = "${config.technet.security.sops.path}/lnxlink.yaml";
                    key = "${hostLower}_password";
                    owner = lib.mkIf (cfg.mode == "user") "beatlink";
                };

                sops.templates."lnxlink.env" = {
                    owner = lib.mkIf (cfg.mode == "user") "beatlink";
                    content = ''
                        LNXLINK_MQTT_USER=${cfg.mqtt.user}
                        LNXLINK_MQTT_PASS=${passwordPlaceholder}
                    '';
                };
            }

            # System Mode ############################################################################################################################
            (lib.mkIf (cfg.mode == "system") {
                services.lnxlink = {
                    enable = true;
                    mode = "system";
                    user = "root";
                    # The desktop build's X11, audio and GIO dependencies buy nothing on a headless machine.
                    package = pkgs.lnxlink.override {
                        withX11 = false;
                        withAudio = false;
                        withGio = false;
                    };
                    environmentFile = config.sops.templates."lnxlink.env".path;
                    inherit settings;
                };

                environment.persistence."/Storage/Services/LNXlink".directories = [ "/var/lib/lnxlink" ];
            })

            # User Mode ##############################################################################################################################
            (lib.mkIf (cfg.mode == "user") {
                home-manager.sharedModules = [ inputs.lnxlink.homeModules.default ];

                home-manager.users.beatlink =
                    { pkgs, ... }:
                    {
                        services.lnxlink = {
                            enable = true;
                            package = pkgs.lnxlink;
                            environmentFile = config.sops.templates."lnxlink.env".path;
                            inherit settings;
                        };

                        home.persistence."/Storage/Apps/TechNet/LNXlink".directories = [
                            ".local/state/lnxlink"
                        ];
                    };
            })
        ]
    );
}
