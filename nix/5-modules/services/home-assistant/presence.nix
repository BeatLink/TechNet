# Presence ###########################################################################################################################################
#
# Home Assistant package that detects Thor and the PineTime over Heimdall's Bluetooth radio.
# Thor only answers while its Bluetooth is switched on, and the PineTime stops advertising while a phone holds its connection.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.homeAssistant;
    thorAddress = "00:E0:4C:23:99:87";
    knownDevices = (pkgs.formats.yaml { }).generate "known_devices.yaml" {
        pinetime = {
            name = "PineTime";
            mac = "BLE_FC:9B:D8:FD:4A:F8";
            track = true;
        };
    };
in
{
    config = lib.mkIf cfg.enable {
        services.home-assistant.config.homeassistant.packages.presence = {
            command_line = [
                {
                    binary_sensor = {
                        name = "Thor Nearby";
                        unique_id = "thor_bluetooth_nearby";
                        command = "${pkgs.bluez}/bin/l2ping -c 1 -t 5 ${thorAddress} > /dev/null 2>&1 && echo ON || echo OFF";
                        device_class = "presence";
                        scan_interval = 60;
                    };
                }
            ];

            device_tracker = [
                {
                    platform = "bluetooth_le_tracker";
                    # known_devices.yaml is a read-only store file, so new devices could not be written to it
                    track_new_devices = false;
                }
            ];
        };

        systemd.services.home-assistant.preStart = lib.mkAfter ''
            ln -fns ${knownDevices} "${config.services.home-assistant.configDir}/known_devices.yaml"
        '';
    };
}
