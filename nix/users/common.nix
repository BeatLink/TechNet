# Users
#
# Configures the user accounts for devices in the TechNet
#

{ config, lib, ... }:
{
    options.technet.users.common.enable =
        lib.mkEnableOption "the settings every TechNet account shares";

    config = lib.mkIf config.technet.users.common.enable {
        users.mutableUsers = false; # Have users be managed by NixOS Config File
        security.sudo.wheelNeedsPassword = false; # Removes the need for entering passwords for sudo
        home-manager.backupFileExtension = "hmbackup"; # Sets the Home Manager Backup File Extension
        home-manager.useGlobalPkgs = true; # Use the system package set so overlays and nixpkgs.config apply to user configs too
    };
}
