# SATA storage: the AHCI controller and SCSI disk drivers, in the initrd so a SATA drive is there for the unlock

{ config, lib, ... }:
{
    options.technet.platforms.storage.sata.enable = lib.mkEnableOption "drives on SATA";

    config = lib.mkIf config.technet.platforms.storage.sata.enable {
        boot.initrd.availableKernelModules = [
            "ahci"
            "sd_mod"
        ];
    };
}
