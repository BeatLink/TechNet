# Odin: the laptop

{ inputs, ... }:
{
    imports = [
        inputs.halon.nixosModules.halon
        inputs.nixos-hardware.nixosModules.lenovo-ideapad-15ach6
        ../../platforms/baremetal-uefi
        ../../0-common
        ../../3-laptop
    ];

    technet.profiles.standard.enable = true;
    technet.profiles.desktop.enable = true;
    nixpkgs.hostPlatform = "x86_64-linux";

    home-manager.sharedModules = [
        inputs.xdg-autostart.homeManagerModules.xdg-autostart
        inputs.gmusicbrowser.homeManagerModules.gmusicbrowser
        inputs.lnxlink.homeModules.default
        inputs.linux-sidebar.homeManagerModules.default
        inputs.halon.homeManagerModules.halon
        inputs.nemo-trilium.homeManagerModules.default
    ];
}
