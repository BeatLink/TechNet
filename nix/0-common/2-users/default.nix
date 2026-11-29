# Users
#
# Configures the user accounts for devices in the TechNet
#

{
    users.mutableUsers = false; # Have users be managed by NixOS Config File
    security.sudo.wheelNeedsPassword = false; # Removes the need for entering passwords for sudo
    home-manager.backupFileExtension = "hmbackup"; # Sets the Home Manager Backup File Extension
    home-manager.useGlobalPkgs = true; # Use the system package set so overlays and nixpkgs.config apply to user configs too
    # Home Manager's master tracks nixos-unstable but lags its release number, so the version check always warns
    home-manager.sharedModules = [ { home.enableNixpkgsReleaseCheck = false; } ];
    imports = [
        ./root.nix
        ./beatlink.nix
    ];
}
