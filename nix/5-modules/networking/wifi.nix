# Wi-Fi ##############################################################################################################################################
#
# A fallback path onto the network: wpa_supplicant joins the fleet's known Wi-Fi networks and networkd takes an address by DHCP. With failover on,
# wifi-failover moves the card to the Thor hotspot after 5 minutes without internet and moves it back once lan0 answers again.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.networking.wifi;
    commonSecrets = "${config.technet.security.sops.commonPath}/networkmanager.yaml";

    # Runs wpa_cli against whichever interface is the Wi-Fi card.
    wifiCli = pkgs.writeShellScript "wifi-cli" ''
        for wireless in /sys/class/net/*/wireless; do
            exec ${pkgs.wpa_supplicant}/bin/wpa_cli -p /run/wpa_supplicant/control -i "$(basename "$(dirname "$wireless")")" "$@"
        done
    '';
in
{
    options.technet.networking.wifi = {
        enable = lib.mkEnableOption "Wi-Fi fallback via wpa_supplicant and systemd-networkd";
        failover.enable = lib.mkEnableOption "automatic failover to the Thor hotspot when the home internet is down";
    };

    config = lib.mkIf cfg.enable (
        lib.mkMerge [

            # Fallback Wi-Fi #########################################################################################################################
            {
                sops.secrets = {
                    technet_wifi_password.sopsFile = commonSecrets;
                    family_home_wifi_password.sopsFile = commonSecrets;
                    family_home_wifi_ssid.sopsFile = "${config.technet.security.sops.commonPath}/family-wifi.yaml";
                };

                sops.templates."wpa_supplicant-secrets.conf" = {
                    content = ''
                        technet_wifi_password=${config.sops.placeholder.technet_wifi_password}
                        family_home_wifi_password=${config.sops.placeholder.family_home_wifi_password}
                    ''
                    + lib.optionalString cfg.failover.enable ''
                        thor_wifi_password=${config.sops.placeholder.thor_wifi_password}
                    '';
                    owner = "wpa_supplicant";
                };

                # Whole network blocks, WPA3 and its WPA2 fallback, since secretsFile can hold passwords but not a network's name
                sops.templates."wpa_supplicant-family-wifi.conf" = {
                    content = ''
                        network={
                          ssid="${config.sops.placeholder.family_home_wifi_ssid}"
                          key_mgmt=WPA-PSK WPA-EAP SAE FT-PSK FT-EAP FT-SAE
                          psk=ext:family_home_wifi_password
                          priority=101
                        }
                        network={
                          ssid="${config.sops.placeholder.family_home_wifi_ssid}"
                          key_mgmt=WPA-PSK WPA-EAP FT-PSK FT-EAP
                          psk=ext:family_home_wifi_password
                          priority=100
                        }
                    '';
                    owner = "wpa_supplicant";
                };

                networking.wireless = {
                    enable = true;
                    userControlled = true;
                    secretsFile = config.sops.templates."wpa_supplicant-secrets.conf".path;
                    extraConfigFiles = [ config.sops.templates."wpa_supplicant-family-wifi.conf".path ];
                    networks = {
                        "TechNet Wi-Fi" = {
                            pskRaw = "ext:technet_wifi_password";
                            hidden = true;
                            priority = 100;
                        };
                    };
                };

                systemd.network.networks."03-wifi" = {
                    matchConfig.WLANInterfaceType = "station";
                    networkConfig.DHCP = "ipv4";
                    dhcpV4Config.RouteMetric = 2048;
                    linkConfig.RequiredForOnline = "no";
                };
            }

            # Hotspot Failover #######################################################################################################################
            (lib.mkIf cfg.failover.enable {
                sops.secrets.thor_wifi_password.sopsFile = commonSecrets;

                networking.wireless.networks."Thor" = {
                    pskRaw = "ext:thor_wifi_password";
                    # Joined only by wifi-failover, since its route takes over from lan0
                    extraConfig = "disabled=1";
                };

                systemd.network.networks."02-wifi-thor" = {
                    matchConfig = {
                        WLANInterfaceType = "station";
                        SSID = "Thor";
                    };
                    networkConfig.DHCP = "ipv4";
                    dhcpV4Config.RouteMetric = 100;
                    linkConfig.RequiredForOnline = "no";
                };

                systemd.services.wifi-failover = {
                    description = "Move ${config.networking.hostName}'s internet onto the Thor hotspot while the home connection is down";
                    wantedBy = [ "multi-user.target" ];
                    after = [ "wpa_supplicant.service" ];
                    path = [
                        pkgs.iputils
                        pkgs.gawk
                    ];
                    script = ''
                        reachable() {
                            for host in 1.1.1.1 8.8.8.8 9.9.9.9; do
                                ping -c 1 -W 5 "$@" "$host" > /dev/null 2>&1 && return 0
                            done
                            return 1
                        }

                        down_since=""
                        while true; do
                            if reachable; then
                                down_since=""
                            else
                                down_since=''${down_since:-$(date +%s)}
                                if (( $(date +%s) - down_since >= 300 )); then
                                    echo "No internet for 5 minutes, switching Wi-Fi to the Thor hotspot"
                                    ${wifiCli} select_network "$(${wifiCli} list_networks | awk -F '\t' '$2 == "Thor" { print $1 }')"
                                    until sleep 120 && reachable -I lan0; do :; done
                                    echo "Internet is back over lan0, switching Wi-Fi back to the home networks"
                                    ${wifiCli} reconfigure
                                    down_since=""
                                fi
                            fi
                            sleep 60
                        done
                    '';
                    serviceConfig = {
                        ExecStopPost = "-${wifiCli} reconfigure";
                        Restart = "always";
                        RestartSec = 30;
                    };
                };
            })
        ]
    );
}
