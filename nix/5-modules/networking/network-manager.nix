# NetworkManager #####################################################################################################################################
#
# NetworkManager with the TechNet Wi-Fi and WireGuard profiles, whose credentials sops renders into env files so none reach the store.
#

{ config, lib, ... }:
{
    options.technet.networking.networkManager.enable =
        lib.mkEnableOption "NetworkManager with the TechNet Wi-Fi and WireGuard profiles";

    config = lib.mkIf config.technet.networking.networkManager.enable (
        lib.mkMerge [

            # NetworkManager #########################################################################################################################
            {
                networking.networkmanager.enable = true;
                users.users.beatlink.extraGroups = lib.mkIf config.technet.users.beatlink.enable [
                    "networkmanager"
                ];
            }

            # Load Wi-Fi Credentials #################################################################################################################
            {
                sops.secrets = {
                    technet_wifi_password.sopsFile = "${config.technet.security.sops.commonPath}/networkmanager.yaml";
                    family_home_wifi_password.sopsFile = "${config.technet.security.sops.commonPath}/networkmanager.yaml";
                    thor_wifi_password.sopsFile = "${config.technet.security.sops.commonPath}/networkmanager.yaml";
                    wireguard_private_key.sopsFile = "${config.technet.security.sops.path}/networkmanager.yaml";
                };

                # The profiles carry these as $VARIABLES that ensureProfiles substitutes with envsubst, so no credential lands in the nix store.
                sops.templates."networkmanager-credentials.env" = {
                    content = ''
                        TECHNET_WIFI_PASSWORD=${config.sops.placeholder.technet_wifi_password}
                        FAMILY_HOME_WIFI_PASSWORD=${config.sops.placeholder.family_home_wifi_password}
                        THOR_WIFI_PASSWORD=${config.sops.placeholder.thor_wifi_password}
                        WIREGUARD_PRIVATE_KEY=${config.sops.placeholder.wireguard_private_key}
                    '';
                };

                # An unset variable becomes nothing, leaving a profile that authenticates with an empty key, so this file has to be present.
                networking.networkmanager.ensureProfiles.environmentFiles = [
                    config.sops.templates."networkmanager-credentials.env".path
                ];
            }

            # Wi-Fi Power Saving #####################################################################################################################
            {
                networking.networkmanager.wifi.powersave = true;
            }

            # Declares Known Profiles ################################################################################################################
            {
                networking.networkmanager.ensureProfiles.profiles = {

                    # Home Wi-Fi ---------------------------------------------------------------------------------------------------------------------
                    "TechNet Wi-Fi" = {
                        connection = {
                            id = "TechNet Wi-Fi";
                            type = "wifi";
                            autoconnect-priority = "100";
                        };
                        wifi = {
                            ssid = "TechNet Wi-Fi";
                            hidden = true;
                            band = lib.mkDefault "a"; # 2.4GHz shares Odin's MT7921 antenna with Bluetooth, lagging its keyboard dongle
                        };
                        wifi-security = {
                            key-mgmt = "wpa-psk";
                            psk = "$TECHNET_WIFI_PASSWORD";
                        };
                        ipv4 = {
                            method = lib.mkDefault "auto";
                            dns = "192.168.0.2";
                            dns-priority = "1"; # Ahead of WireGuard's 2, so at home Pi-hole is asked over the LAN and answers with LAN addresses
                        };
                        ipv6.method = "disabled";
                    };

                    # Family Wi-Fi -------------------------------------------------------------------------------------------------------------------
                    "Digicel_5G_WiFi_5tDQ" = {
                        connection = {
                            id = "Digicel_5G_WiFi_5tDQ";
                            type = "wifi";
                            autoconnect-priority = "100";
                        };
                        wifi.ssid = "Digicel_5G_WiFi_5tDQ";
                        wifi-security = {
                            key-mgmt = "wpa-psk";
                            psk = "$FAMILY_HOME_WIFI_PASSWORD";
                        };
                        ipv4.method = "auto";
                        ipv6.method = "disabled";
                    };

                    # Mobile Hotspot -----------------------------------------------------------------------------------------------------------------
                    "Thor Hotspot" = {
                        connection = {
                            id = "Thor Hotspot";
                            type = "wifi";
                            autoconnect-priority = "50"; # Fallback with the two above preferred
                        };
                        wifi.ssid = "Thor";
                        wifi-security = {
                            key-mgmt = "wpa-psk";
                            psk = "$THOR_WIFI_PASSWORD";
                        };
                        ipv4.method = "auto";
                        ipv6.method = "disabled";
                    };

                };

            }

            # Setup Wireguard NM PRofile #############################################################################################################
            {
                # The peer endpoint is the home connection's dynamic-DNS name, picked up as $TECHNET_DDNS_HOSTNAME rather than a literal.
                sops.templates."networkmanager-ddns.env" = {
                    content = ''
                        TECHNET_DDNS_HOSTNAME=${config.sops.placeholder.ddns_hostname}
                    '';
                };

                networking.networkmanager.ensureProfiles.environmentFiles = [
                    config.sops.templates."networkmanager-ddns.env".path
                ];

                networking.networkmanager.ensureProfiles.profiles = {
                    "TechNet WireGuard (Split Tunnel)" = {
                        connection = {
                            id = "TechNet Wireguard (Split Tunnel)";
                            type = "wireguard";
                            interface-name = "wireguard0";
                            autoconnect = "true";
                        };

                        wireguard = {
                            private-key = "$WIREGUARD_PRIVATE_KEY";
                            listen-port = "51820";
                            peer-routes = "true";
                        };
                        "wireguard-peer.SLW2DFKk+Cf5K5KZl0OLYrEGyqTCqYHBKV2mTA3W2hQ=" = {
                            endpoint = "$TECHNET_DDNS_HOSTNAME:51820";
                            persistent-keepalive = 25;
                            allowed-ips = "10.100.100.0/24";
                        };
                        ipv4 = {
                            method = "manual";
                            dns = "10.100.100.1;";
                            dns-priority = 2;
                        };
                        ipv6.method = "ignore";
                    };

                    "TechNet WireGuard (Full Tunnel)" = {
                        connection = {
                            id = "TechNet Wireguard (Full Tunnel)";
                            type = "wireguard";
                            interface-name = "wireguard0";
                        };

                        wireguard = {
                            private-key = "$WIREGUARD_PRIVATE_KEY";
                            listen-port = "51820";
                            peer-routes = "true";
                        };
                        "wireguard-peer.SLW2DFKk+Cf5K5KZl0OLYrEGyqTCqYHBKV2mTA3W2hQ=" = {
                            endpoint = "$TECHNET_DDNS_HOSTNAME:51820";
                            persistent-keepalive = 25;
                            allowed-ips = "0.0.0.0/0";
                        };
                        ipv4 = {
                            method = "manual";
                            dns = "10.100.100.1;";
                            dns-priority = 2;
                        };
                        ipv6.method = "ignore";
                    };
                };
            }

        ]
    );
}
