# Bluetooth ##########################################################################################################################################
#
# A dual-mode controller that powers on at boot and stays discoverable and pairable, with pairings kept under /Storage.
#

{ config, lib, ... }:
{
    options.technet.networking.bluetooth.enable =
        lib.mkEnableOption "an always-discoverable Bluetooth controller";

    config = lib.mkIf config.technet.networking.bluetooth.enable {
        hardware.bluetooth = {
            enable = true; # enables support for Bluetooth
            powerOnBoot = true; # powers up the default Bluetooth controller on boot
            settings = {
                General = {
                    ControllerMode = "dual"; # Enables both classic bluetooth and bluetooth low energy
                    Experimental = true; # Show battery charge of Bluetooth devices
                    DiscoverableTimeout = "0"; # Always discoverable
                    PairableTimeout = "0"; # Always pairable
                    AutoEnable = "true"; # Enable adapters on boot
                };
            };
        };
        environment.persistence."/Storage/Apps/System/Bluetooth".directories = [ "/var/lib/bluetooth" ];
    };
}
