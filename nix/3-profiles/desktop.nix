# Desktop profile: base graphical defaults (fonts, dconf, Nemo bookmarks, boot splash, shader cache); each flag is a default a host can override

{ config, lib, ... }:
{
    options.technet.profiles.desktop.enable = lib.mkEnableOption "the desktop profile";

    config = lib.mkIf config.technet.profiles.desktop.enable {
        technet = {
            desktop = {
                fonts.enable = lib.mkDefault true;
                dconf.enable = lib.mkDefault true;
                shaderCache.enable = lib.mkDefault true;
            };
            apps.nemo.enable = lib.mkDefault true;
            boot.splash.enable = lib.mkDefault true;
        };
    };
}
