# Hardware ###########################################################################################################################################
#
# Per-host WD backup disk udev timeout (matched by serial) and drive temperature monitoring.
#

{
    boot.initrd.availableKernelModules = [ "xhci_pci" ];

    services.udev.extraRules = ''
        # Give the drive three minutes to answer: it pauses for long stretches while rewriting, and a timeout would disconnect it mid-write
        ACTION=="add|change", SUBSYSTEM=="block", KERNEL=="sd[a-z]", ENV{ID_SERIAL_SHORT}=="WCJ9HXR9", ATTR{device/timeout}="180"

        # Do not use the drive's timing as a source of randomness
        ACTION=="add|change", SUBSYSTEM=="block", KERNEL=="sd[a-z]", ENV{ID_SERIAL_SHORT}=="WCJ9HXR9", ATTR{queue/add_random}="0"
    '';

    technet.hardware.hddtemp = {
        enable = true;
        drives = [
            "/dev/disk/by-id/ata-ST5000LM000-2U8170_WCJ9HXR9"
            "/dev/disk/by-id/ata-Dogfish_SSD_64GB_5E56255506071556041"
        ];
        dbEntries = [
            "\"ST5000LM000-2U8170\" 194 C \"Seagate ST5000LM000\""
            "\"Dogfish SSD 64GB\" 194 C \"Dogfish SSD 64GB\""
        ];
    };
}
