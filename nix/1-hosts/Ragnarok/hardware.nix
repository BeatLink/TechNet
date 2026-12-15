# Hardware ###########################################################################################################################################
#
# Per-host backup disk udev timeout (matched by serial) and drive temperature monitoring.
#

{
    boot.initrd.availableKernelModules = [ "xhci_pci" ];

    services.udev.extraRules = ''
        # Give the drive three minutes to answer: it pauses for long stretches while rewriting, and a timeout would disconnect it mid-write
        ACTION=="add|change", SUBSYSTEM=="block", KERNEL=="sd[a-z]", ENV{ID_SERIAL_SHORT}=="18BPSDNPS", ATTR{device/timeout}="180"

        # Do not use the drive's timing as a source of randomness
        ACTION=="add|change", SUBSYSTEM=="block", KERNEL=="sd[a-z]", ENV{ID_SERIAL_SHORT}=="18BPSDNPS", ATTR{queue/add_random}="0"
    '';

    technet.hardware.hddtemp = {
        enable = true;
        drives = [
            "/dev/disk/by-id/ata-TOSHIBA_MQ04ABF100_18BPSDNPS"
            "/dev/disk/by-id/ata-Dogfish_SSD_64GB_5E56255506071556041"
        ];
        dbEntries = [
            "\"TOSHIBA MQ04ABF100\" 194 C \"Toshiba MQ04ABF100\""
            "\"Dogfish SSD 64GB\" 194 C \"Dogfish SSD 64GB\""
        ];
    };
}
