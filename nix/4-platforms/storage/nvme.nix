# NVMe storage: the NVMe driver, in the initrd so an NVMe drive is there for the unlock

{ config, lib, ... }:
{
    options.technet.platforms.storage.nvme.enable = lib.mkEnableOption "drives on NVMe";

    config = lib.mkIf config.technet.platforms.storage.nvme.enable {
        boot.initrd.availableKernelModules = [ "nvme" ];
    };
}
