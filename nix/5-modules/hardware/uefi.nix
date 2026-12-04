# UEFI ###############################################################################################################################################
#
# Whether the boot loader may write EFI variables.
#

{ config, lib, ... }:
{
    options.technet.hardware.uefi.enable = lib.mkEnableOption "the UEFI boot loader settings";

    config = lib.mkIf config.technet.hardware.uefi.enable {
        boot.loader.efi.canTouchEfiVariables = lib.mkDefault false; # The Acer's firmware under Ragnarok breaks if written to; only the laptop overrides this
    };
}
