args@{
    config,
    lib,
    pkgs,
    inputs,
    ...
}:
let
    mod =
        (
            # Helper Scripts
            #
            # Small scripts shared by the modules in this directory. They are exposed through pkgs by the overlay below so
            # that every module referring to them resolves to the same store path.
            #
            # The overlay for the overview and show desktop scripts lives in ./overview.nix, next to the module that
            # documents why they exist.
            #

            { ... }:
            {
                sops.secrets = {
                    home_latitude = {
                        sopsFile = "${config.technet.security.sops.commonPath}/location.yaml";
                        owner = "beatlink";
                    };
                    home_longitude = {
                        sopsFile = "${config.technet.security.sops.commonPath}/location.yaml";
                        owner = "beatlink";
                    };
                };

                nixpkgs.overlays = [
                    (final: prev: {
                        # Succeeds when the machine is running off a wall socket rather than the battery.
                        hypr-on-mains = final.writeShellApplication {
                            name = "hypr-on-mains";
                            runtimeInputs = with final; [ coreutils ];
                            text = ''
                                for supply in /sys/class/power_supply/*; do
                                    if [ "$(cat "$supply/type" 2>/dev/null)" = "Mains" ] &&
                                       [ "$(cat "$supply/online" 2>/dev/null)" = "1" ]; then
                                        exit 0
                                    fi
                                done
                                exit 1
                            '';
                        };

                        # Prints the current weather from OpenMeteo as the JSON object Waybar expects.
                        hypr-weather = final.writeShellApplication {
                            name = "hypr-weather";
                            runtimeInputs = with final; [
                                coreutils
                                curl
                                jq
                            ];
                            text = ''
                                weather_unavailable() {
                                    jq -nc '{text: "", tooltip: "Weather unavailable", class: "offline"}'
                                    exit 0
                                }

                                latitude=$(cat ${config.sops.secrets.home_latitude.path} 2>/dev/null) || weather_unavailable
                                longitude=$(cat ${config.sops.secrets.home_longitude.path} 2>/dev/null) || weather_unavailable

                                response=$(
                                    curl -fsS --max-time 15 \
                                        "https://api.open-meteo.com/v1/forecast?latitude=$latitude&longitude=$longitude&current=temperature_2m,relative_humidity_2m,apparent_temperature,weather_code&temperature_unit=celsius&timezone=auto" \
                                        2>/dev/null
                                ) || weather_unavailable

                                # WMO weather interpretation codes, as used by OpenMeteo. Grouped rather than enumerated so
                                # that unlisted codes still fall through to a sensible description.
                                printf '%s' "$response" | jq -c '
                                    .current as $c
                                    | ($c.weather_code // -1) as $code
                                    | (
                                        if   $code == 0            then "Clear"
                                        elif $code <= 2            then "Partly cloudy"
                                        elif $code == 3            then "Overcast"
                                        elif $code <= 48           then "Fog"
                                        elif $code <= 57           then "Drizzle"
                                        elif $code <= 67           then "Rain"
                                        elif $code <= 77           then "Snow"
                                        elif $code <= 82           then "Showers"
                                        elif $code <= 86           then "Snow showers"
                                        elif $code <= 99           then "Thunderstorm"
                                        else "Unknown"
                                        end
                                    ) as $desc
                                    | {
                                        text: "\($desc) \($c.temperature_2m | round)°C",
                                        tooltip: "\($desc)\nTemperature: \($c.temperature_2m)°C\nFeels like: \($c.apparent_temperature)°C\nHumidity: \($c.relative_humidity_2m)%",
                                        class: "weather"
                                    }
                                '
                            '';
                        };
                    })
                ];
            }
        )
            args;
in
{
    config = lib.mkIf config.technet.desktop.hyprland.enable (mod.config or mod);
}
