# USB storage: the xHCI controller and USB mass-storage drivers, in the initrd so a drive in a USB enclosure is there for the unlock

{ config, lib, ... }:
{
    options.technet.platforms.storage.usb.enable = lib.mkEnableOption "drives on USB";

    config = lib.mkIf config.technet.platforms.storage.usb.enable {
        boot.initrd.availableKernelModules = [
            "xhci_pci"
            "usb_storage"
            "uas"
            "sd_mod"
        ];
    };
}
