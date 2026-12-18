# Home Assistant #####################################################################################################################################
#
# Home automation server managing lighting, climate, presence, safety, and security.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.homeAssistant;
in
{
    options.technet.services.homeAssistant = {
        enable = lib.mkEnableOption "Home Assistant home automation server";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "home-assistant.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 8123;
            description = "Loopback HTTP port for Home Assistant.";
        };
    };

    config = lib.mkIf cfg.enable {
        technet.filesystems.storage.dependents = [ "home-assistant" ];
        services.home-assistant = {
            enable = true;

            # Phase 1 of the declarative migration: everything that lived in
            # configuration.yaml is now defined here. With configWritable left at its
            # default (false), the module renders this attrset to
            # /etc/home-assistant/configuration.yaml and symlinks it into configDir,
            # so the file is read-only and Nix is the single source of truth.
            #
            # Automations, scripts and scenes stay as !include directives pointing at
            # their own YAML files so they remain editable from the UI. Those are
            # later phases. The module's YAML renderer unquotes strings of the form
            # "!tag argument", which is what makes these includes work.
            config = {
                # Loads the default set of integrations. Do not remove.
                default_config = { };

                api = { };

                # The loopback bind and proxy trust live in .storage/http (Settings > System > Network); HA ignores an http block here.

                automation = "!include automations.yaml";
                script = "!include scripts.yaml";
                scene = "!include scenes.yaml";

                homeassistant = {
                    # VLC fetches media over HTTP, and HA only listens on loopback, so this must be a name nginx serves.
                    internal_url = "https://${cfg.domain}";
                    allowlist_external_dirs = [
                        "/Storage/Files/15-Fun/Music"
                        "/Storage/Files/15-Fun/Sounds"
                    ];
                    media_dirs = {
                        music = "/Storage/Files/15-Fun/Music";
                        sounds = "/Storage/Files/15-Fun/Sounds";
                    };
                };

                sensor = [
                    {
                        platform = "time_date";
                        display_options = [
                            "time"
                            "date"
                            "date_time"
                            "date_time_utc"
                            "date_time_iso"
                            "time_date"
                            "time_utc"
                        ];
                    }
                ];

                alarm_control_panel = [
                    {
                        platform = "manual";
                        unique_id = "home_alarm";
                        name = "Home Alarm";
                        code_arm_required = false;
                        arming_time = 30;
                        delay_time = 120;
                        trigger_time = 60;
                        arming_states = [ "armed_away" ];
                        disarmed.trigger_time = 0;
                    }
                ];

                # Lovelace is UI-managed. Every dashboard -- Overview, Map -- lives in
                # .storage, and dashboards below stays empty because per-dashboard
                # config declares YAML dashboards only: its schema requires mode
                # "yaml" and a filename, so a storage dashboard cannot be named there
                # at all. Declaring nothing is what leaves them to the UI.
                #
                # resource_mode is pinned because the module defaults it to "yaml"
                # whenever customLovelaceModules is non-empty. The resource list Nix
                # generates points at versioned filenames ("<name>.js?version=..."),
                # whereas the resources already registered in .storage use bare names.
                # Flipping to "yaml" therefore swaps the URLs of every loaded module
                # at once; keep it on "storage" until both sides can change together.
                #
                # In storage mode the generated lovelace.resources list below is
                # inert: HA reads .storage/lovelace_resources instead.
                #
                # Note that mini-graph-card and mini-media-player are built by Nix but
                # have never been registered as resources, so they are not loaded
                # today either. Worth resolving when Lovelace itself is migrated.
                lovelace = {
                    resource_mode = "storage";
                };

                # Inline theme definitions. These stay in config rather than using the
                # services.home-assistant.themes option, which takes theme *packages*
                # (pkgs.home-assistant-themes.*) and not inline colour definitions.
                frontend.themes = {
                    normal = {
                        primary-color = "#00ACFF";
                        accent-color = "orange";
                    };
                    warning = {
                        primary-color = "orange";
                        accent-color = "orange";
                    };
                    danger = {
                        primary-color = "red";
                        accent-color = "red";
                    };
                };
            };

            configDir = "/Storage/Services/Home-Assistant/config";
            extraComponents = [
                "esphome"
                "met"
                "radio_browser"
                "ssdp"
                "stream"
                "mobile_app"
                "dhcp"
                "mqtt"
                "open_meteo"
                "vlc_telnet"
                "music_assistant"
                "motioneye"
                "bluetooth"
                "bluetooth_le_tracker"
                "command_line"
                # "traccar"                                                 # Traccar is switched off (see traccar.nix)
            ];
            # nixpkgs' own build, which cache.nixos.org serves; an override is rebuilt here from source with its timing-sensitive tests
            customComponents = [
                pkgs.home-assistant-custom-components.frigate
            ];
            customLovelaceModules = with pkgs.home-assistant-custom-lovelace-modules; [
                mushroom
                horizon-card
                advanced-camera-card
                mini-graph-card
                mini-media-player
            ];
        };

        systemd.tmpfiles.settings."Home-Assistant" = {
            "/Storage/Services/Home-Assistant" = {
                d = {
                    user = "hass";
                    group = "hass";
                    mode = "0750";
                };
                Z = {
                    user = "hass";
                    group = "hass";
                    mode = "0750";
                };
            };
            "/Storage/Files/15-Fun/Music"."a+".argument = "u:hass:rx";
            "/Storage/Files/15-Fun/Sounds"."a+".argument = "u:hass:rx";
        };

        technet.services.nginx.vhosts.home-assistant = lib.mkIf config.technet.services.nginx.enable {
            inherit (cfg) domain port;
        };
    };
}
