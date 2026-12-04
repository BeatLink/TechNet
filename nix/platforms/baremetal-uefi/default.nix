# Bare-metal UEFI: a physical machine booting from UEFI firmware

{ lib, ... }:
{
    technet.hardware = {
        uefi.enable = lib.mkDefault true;
        systemdBoot.enable = lib.mkDefault true;
    };
}
