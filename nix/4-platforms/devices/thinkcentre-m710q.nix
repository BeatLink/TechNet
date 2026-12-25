# Lenovo ThinkCentre M710q Tiny: a desktop with one NVMe-only M.2 slot, one 2.5" SATA bay and Intel Ethernet

{ config, lib, ... }:
{
    options.technet.platforms.devices.thinkcentreM710q.enable =
        lib.mkEnableOption "the Lenovo ThinkCentre M710q Tiny platform";

    config = lib.mkIf config.technet.platforms.devices.thinkcentreM710q.enable {
        technet.platforms = {
            architecture.x86_64.enable = lib.mkDefault true;
            boot.uefi.enable = lib.mkDefault true;
            cpu.intel.enable = lib.mkDefault true;
            gpu.intel.enable = lib.mkDefault true;
            network.intelEthernet.enable = lib.mkDefault true;
            storage = {
                sata.enable = lib.mkDefault true;
                nvme.enable = lib.mkDefault true;
                usb.enable = lib.mkDefault true; # An M.2 SATA root drive only fits this machine in a USB enclosure
            };
        };
    };
}
