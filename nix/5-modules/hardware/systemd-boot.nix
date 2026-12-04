# Systemd Boot #######################################################################################################################################
#
# Systemd owns the whole path: systemd-boot as the EFI loader, then systemd in the initrd for early userspace.
#

{ config, lib, ... }:
{
    options.technet.hardware.systemdBoot.enable =
        lib.mkEnableOption "systemd-boot and the systemd initrd";

    config = lib.mkIf config.technet.hardware.systemdBoot.enable {
        boot.loader = {
            grub.enable = false;
            systemd-boot = {
                enable = lib.mkDefault true;
                configurationLimit = 5; # Limited to save storage space.
            };
            timeout = 5;
        };

        boot.initrd.enable = true;
    };
}
