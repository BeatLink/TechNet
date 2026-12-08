# Realtek PCIe SD card reader in initrd

{ config, lib, ... }:
{
    options.technet.platforms.storage.sdCard.enable =
        lib.mkEnableOption "Realtek PCIe SD card reader (rtsx_pci_sdmmc) in initrd";

    config = lib.mkIf config.technet.platforms.storage.sdCard.enable {
        boot.initrd.availableKernelModules = [ "rtsx_pci_sdmmc" ];
    };
}
