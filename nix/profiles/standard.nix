# Standard profile: the baseline every TechNet host starts from; each flag is a default a host can override

{ config, lib, ... }:
{
    options.technet.profiles.standard.enable = lib.mkEnableOption "the standard baseline profile";

    config = lib.mkIf config.technet.profiles.standard.enable {
        technet.system.locale.enable = lib.mkDefault true;
        technet.system.dbus.enable = lib.mkDefault true;
        technet.core.fileLimits.enable = lib.mkDefault true;
        technet.core.magicSysrq.enable = lib.mkDefault true;
        technet.core.rebootOnPanic.enable = lib.mkDefault true;
        technet.hardware.fwupd.enable = lib.mkDefault true;
    };
}
