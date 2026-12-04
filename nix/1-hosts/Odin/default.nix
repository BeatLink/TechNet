# Odin: the laptop

{ config, inputs, ... }:
{
    imports = [
        ./identity.nix
        inputs.halon.nixosModules.halon
        inputs.nixos-hardware.nixosModules.lenovo-ideapad-15ach6
        ../../0-common
        ../../3-laptop
    ];

    networking.hostName = "Odin";

    technet.platforms = {
        architecture.x86_64.enable = true;
        boot.uefi.enable = true;
    };
    technet.profiles.standard.enable = true;
    technet.profiles.desktop.enable = true;
    technet.networking.networkManager.enable = true;
    technet.networking.bluetooth.enable = true;

    technet.services.xBackups.source.enable = true;
    technet.services.xBackups.agent = {
        enable = true;
        url = "wss://backups.heimdall.technet/api/agent";
    };

    networking.networkmanager.ensureProfiles.profiles = {
        "TechNet Wi-Fi".ipv4 = {
            method = "manual";
            addresses = "${config.technet.host.addresses.lan}/24";
            gateway = "192.168.0.1"; # Static addressing runs no DHCP, so without this nothing gives the main table a default route.
        };
        "TechNet WireGuard (Split Tunnel)".ipv4.addresses = "${config.technet.host.addresses.wireguard}/24";
        "TechNet WireGuard (Full Tunnel)".ipv4.addresses = "${config.technet.host.addresses.wireguard}/24";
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
