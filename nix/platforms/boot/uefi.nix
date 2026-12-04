# UEFI boot: a machine booting from UEFI firmware through systemd-boot

{ config, lib, ... }:
{
    options.technet.platforms.boot.uefi.enable = lib.mkEnableOption "the UEFI boot platform";

    config = lib.mkIf config.technet.platforms.boot.uefi.enable {
        technet.hardware = {
            uefi.enable = lib.mkDefault true;
            systemdBoot.enable = lib.mkDefault true;
        };
    };
}
