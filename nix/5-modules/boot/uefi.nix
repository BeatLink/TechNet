# UEFI ###############################################################################################################################################
#
# Whether the boot loader may write EFI variables.
#

{ config, lib, ... }:
{
    options.technet.boot.uefi.enable = lib.mkEnableOption "the UEFI boot loader settings";

    config = lib.mkIf config.technet.boot.uefi.enable {
        boot.loader.efi.canTouchEfiVariables = lib.mkDefault false; # Hosts boot from the fallback path; only Odin overrides this
    };
}
