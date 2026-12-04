# Ragnarok: the backup server

{
    imports = [
        ../../platforms/baremetal-uefi
        ../../0-common
        ../../1-backup-server
    ];

    technet.profiles.standard.enable = true;
    technet.profiles.desktop.enable = true;
    nixpkgs.hostPlatform = "x86_64-linux";
}
