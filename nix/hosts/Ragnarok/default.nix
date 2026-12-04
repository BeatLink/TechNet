# Ragnarok: the backup server

{
    imports = [
        ../../0-common
        ../../1-backup-server
    ];

    technet.profiles.standard.enable = true;
    nixpkgs.hostPlatform = "x86_64-linux";
}
