# Thor: the PinePhone

{
    imports = [
        ../../0-common
        ../../5-phone
    ];

    technet.profiles.standard.enable = true;
    technet.profiles.desktop.enable = true;
    technet.hardware.systemdBoot.enable = true;
    nixpkgs.hostPlatform = "aarch64-linux";
}
