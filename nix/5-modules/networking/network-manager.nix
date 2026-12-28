# NetworkManager #####################################################################################################################################
#
# NetworkManager with the TechNet Wi-Fi profiles, whose credentials sops renders into env files so none reach the store. The WireGuard profiles
# are in wireguard/network-manager.nix.
#

{ config, lib, ... }:
{
    options.technet.networking.networkManager.enable =
        lib.mkEnableOption "NetworkManager with the TechNet Wi-Fi profiles";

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
                    family_home_wifi_ssid.sopsFile = "${config.technet.security.sops.commonPath}/family-wifi.yaml";
                    thor_wifi_password.sopsFile = "${config.technet.security.sops.commonPath}/networkmanager.yaml";
                };

                # The profiles carry these as $VARIABLES that ensureProfiles substitutes with envsubst, so no credential lands in the nix store.
                sops.templates."networkmanager-credentials.env" = {
                    content = ''
                        TECHNET_WIFI_PASSWORD=${config.sops.placeholder.technet_wifi_password}
                        FAMILY_HOME_WIFI_PASSWORD=${config.sops.placeholder.family_home_wifi_password}
                        FAMILY_HOME_WIFI_SSID=${config.sops.placeholder.family_home_wifi_ssid}
                        THOR_WIFI_PASSWORD=${config.sops.placeholder.thor_wifi_password}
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
                            dns-priority = "3"; # Behind WireGuard's 2, so Pi-hole is asked over the tunnel and answers with addresses that work anywhere
                        };
                        ipv6.method = "disabled";
                    };

                    # Family Wi-Fi -------------------------------------------------------------------------------------------------------------------
                    "Family Wi-Fi" = {
                        connection = {
                            id = "Family Wi-Fi";
                            type = "wifi";
                            autoconnect-priority = "100";
                        };
                        wifi.ssid = "$FAMILY_HOME_WIFI_SSID";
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

        ]
    );
}
