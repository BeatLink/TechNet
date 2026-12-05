{
    boot.initrd.availableKernelModules = [
        "rtsx_pci_sdmmc" # The SD card reader
        # Ethernet drivers, Intel onboard and Realtek, which the initrd's WireGuard needs for remote unlock
        "e1000e"
        "r8169"
    ];
}
