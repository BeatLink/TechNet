# Desktop profile: what a host with a graphical session needs; each flag is a default a host can override

{ config, lib, ... }:
{
    options.technet.profiles.desktop.enable = lib.mkEnableOption "the desktop profile";

    config = lib.mkIf config.technet.profiles.desktop.enable {
        technet.desktop.fonts.enable = lib.mkDefault true;
        technet.desktop.dconf.enable = lib.mkDefault true;
        technet.apps.nemo.enable = lib.mkDefault true;
        technet.boot.splash.enable = lib.mkDefault true;
        technet.desktop.shaderCache.enable = lib.mkDefault true;
    };
}
