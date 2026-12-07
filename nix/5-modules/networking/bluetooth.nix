# Bluetooth ##########################################################################################################################################
#
# Bluetooth controller support, with optional always-discoverable pairing and persisted pairings under /Storage.
#

{ config, lib, ... }:
let
    cfg = config.technet.networking.bluetooth;
in
{
    options.technet.networking.bluetooth = {
        enable = lib.mkEnableOption "Bluetooth controller support";
        pairing.enable = lib.mkEnableOption "an always-discoverable, always-pairable controller with persisted pairings";
    };

    config = lib.mkIf cfg.enable (
        lib.mkMerge [
            {
                hardware.bluetooth = {
                    enable = true;
                    powerOnBoot = true;
                };
            }

            (lib.mkIf cfg.pairing.enable {
                hardware.bluetooth.settings.General = {
                    ControllerMode = "dual";
                    Experimental = true;
                    DiscoverableTimeout = "0";
                    PairableTimeout = "0";
                    AutoEnable = "true";
                };
                environment.persistence."/Storage/Apps/System/Bluetooth".directories = [ "/var/lib/bluetooth" ];
            })
        ]
    );
}
