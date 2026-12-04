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

    technet.host = {
        lanAddress = "192.168.0.3";
        wireguardAddress = "10.100.100.2";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINnDCoaEbXWh0rJshd2alkRQrGo+jsmKssXXMVbivl4p";
        sshInitrdHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICRPO+0Y6QP2ifSA5uMXaIn+aIzUnQFdShRp7QdeSNhg";
        sshAliases = true;
    };

    home-manager.sharedModules = [
        inputs.xdg-autostart.homeManagerModules.xdg-autostart
        inputs.gmusicbrowser.homeManagerModules.gmusicbrowser
        inputs.lnxlink.homeModules.default
        inputs.linux-sidebar.homeManagerModules.default
        inputs.halon.homeManagerModules.halon
        inputs.nemo-trilium.homeManagerModules.default
    ];
}
