# Hardware Configuration #############################################################################################################################
#
# Kernel modules, CPU, firmware and boot loader settings for this laptop.
#

{ lib, ... }:
{
    config = lib.mkMerge [

        # Kernel #####################################################################################################################################
        {
            boot = {
                initrd.availableKernelModules = [
                    "xhci_pci"
                    "usbhid"
                    "mt7921e"
                    "ideapad_laptop"
                ];
                kernelParams = [ "pcie_aspm=off" ];
            };
        }

        # Boot Loader ################################################################################################################################
        {
            boot.loader.efi.canTouchEfiVariables = true;
        }

        # CPU and Firmware ###########################################################################################################################
        {
            hardware = {
                cpu.amd.ryzen-smu.enable = true;
            };
        }
    ];
}
