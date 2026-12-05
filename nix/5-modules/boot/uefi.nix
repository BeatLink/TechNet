# UEFI ###############################################################################################################################################
#
# Whether the boot loader may write EFI variables.
#

{ config, lib, ... }:
{
    options.technet.boot.uefi.enable = lib.mkEnableOption "the UEFI boot loader settings";

    config = lib.mkIf config.technet.boot.uefi.enable {
        boot.loader.efi.canTouchEfiVariables = lib.mkDefault false; # The Acer's firmware under Ragnarok breaks if written to; only the laptop overrides this
    };
}
