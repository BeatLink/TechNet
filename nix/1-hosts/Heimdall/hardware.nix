# Hardware ###########################################################################################################################################
#
# Per-host SATA data SSD temperature monitoring.
#

{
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
