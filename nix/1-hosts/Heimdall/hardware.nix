# Hardware ###########################################################################################################################################
#
# Board-specific initrd drivers (SD card reader, onboard Intel/Realtek NICs for initrd WireGuard unlock) and hddtemp for the SATA data SSD.
#

{
    boot.initrd.availableKernelModules = [
        "rtsx_pci_sdmmc" # The SD card reader
        # Ethernet drivers, Intel onboard and Realtek, which the initrd's WireGuard needs for remote unlock
        "e1000e"
        "r8169"
    ];

    technet.hardware.hddtemp = {
        enable = true;
        drives = [
            "/dev/disk/by-id/ata-ADATA_SU720_2K442LSNKEEX"
        ];
        dbEntries = [
            "\"ADATA SU720\" 194 C \"ADATA SU720\""
        ];
    };
}
