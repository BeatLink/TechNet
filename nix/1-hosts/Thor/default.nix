# Thor: the PinePhone

{
    imports = [
        ./identity.nix
        ../../0-common
        ../../5-phone
    ];

    networking.hostName = "Thor";

    technet.profiles.standard.enable = true;
    technet.profiles.desktop.enable = true;
    technet.networking.networkManager.enable = true;
    technet.hardware.systemdBoot.enable = true;
    nixpkgs.hostPlatform = "aarch64-linux";

}
