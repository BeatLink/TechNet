# Rock64: the spare ARM board, kept buildable but not deployed

{
    imports = [
        ../../0-common
        ../../6-rock64
    ];

    technet.profiles.standard.enable = true;
    nixpkgs.hostPlatform = "aarch64-linux";
}
