# Rock64: the spare ARM board, kept buildable but not deployed

{
    imports = [
        ../../0-common
        ../../6-rock64
    ];

    networking.hostName = "Rock64";

    technet.profiles.standard.enable = true;
    technet.profiles.desktop.enable = true;
    technet.hardware.systemdBoot.enable = true;
    nixpkgs.hostPlatform = "aarch64-linux";
}
