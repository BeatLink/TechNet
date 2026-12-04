# Thor: the PinePhone

{
    imports = [
        ../../0-common
        ../../5-phone
    ];

    networking.hostName = "Thor";

    technet.profiles.standard.enable = true;
    technet.profiles.desktop.enable = true;
    technet.networking.networkManager.enable = true;
    technet.hardware.systemdBoot.enable = true;
    nixpkgs.hostPlatform = "aarch64-linux";

    technet.host = {
        lanAddress = "192.168.0.5";
        wireguardAddress = "10.100.100.4";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMy7r0+HLy2pOSH8Je8IEUty7j2qHHbcpHWMo1Xdg0mU";
        # The initrd has no WireGuard, so it answers only on the LAN address, and Thor gets no WireGuard-based aliases
        sshInitrdHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIP0HPTCMyqXEvmT4MxXqMVLqhEY016PYyMo/mnd4fZu8";
    };
}
