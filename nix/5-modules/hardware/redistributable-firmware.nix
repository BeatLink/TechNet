# Redistributable Firmware ###########################################################################################################################
#
# The firmware blobs linux-firmware may redistribute, which most Wi-Fi, Bluetooth and GPU drivers need to load.
#

{ config, lib, ... }:
{
    options.technet.hardware.redistributableFirmware.enable =
        lib.mkEnableOption "the redistributable linux-firmware blobs";

    config = lib.mkIf config.technet.hardware.redistributableFirmware.enable {
        hardware.enableRedistributableFirmware = true;
    };
}
