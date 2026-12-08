# Gaming profile: Steam, Heroic, itch, and game mod launchers

{ config, lib, ... }:
{
    options.technet.profiles.gaming.enable = lib.mkEnableOption "the gaming profile";

    config = lib.mkIf config.technet.profiles.gaming.enable {
        technet.apps.fun = {
            ckan.enable = lib.mkDefault true;
            heroic.enable = lib.mkDefault true;
            itch.enable = lib.mkDefault true;
            nitrox.enable = lib.mkDefault true;
            steam.enable = lib.mkDefault true;
        };
    };
}
