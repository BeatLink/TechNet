# Acer Aspire E5-575: a laptop run as a server with its lid shut, on standby since Ragnarok moved to a ThinkCentre (docs/ragnarok.md)
# Its firmware breaks if EFI variables are written, so canTouchEfiVariables must stay false on it

{ config, lib, ... }:
{
    options.technet.platforms.devices.aspireE5575.enable =
        lib.mkEnableOption "the Acer Aspire E5-575 laptop platform";

    config = lib.mkIf config.technet.platforms.devices.aspireE5575.enable {
        boot.initrd.availableKernelModules = [ "xhci_pci" ];

        technet = {
            platforms = {
                architecture.x86_64.enable = lib.mkDefault true;
                boot.uefi.enable = lib.mkDefault true;
                cpu.intel.enable = lib.mkDefault true;
                gpu.intel.enable = lib.mkDefault true;
                network.realtekEthernet.enable = lib.mkDefault true;
                storage.sata.enable = lib.mkDefault true;
            };
            hardware.lidClosedServer.enable = lib.mkDefault true;
        };
    };
}
