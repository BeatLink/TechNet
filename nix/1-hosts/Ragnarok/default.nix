# Ragnarok: the backup server

{
    imports = [
        ./identity.nix
        ./syncthing.nix
        ../../1-backup-server
    ];

    networking.hostName = "Ragnarok";

    technet.services.xNix.agent.enable = true;
    technet.services.xMonitor.agent.enable = true;

    # btrfs on LUKS is a leftover from the Rock64 this host first ran on; x86 would be as fast on ZFS, but switching means a reformat
    technet.filesystems.root.backend = "btrfs-luks";
    disko.devices.disk.root-drive.device = "/dev/disk/by-id/ata-Dogfish_SSD_64GB_5E56255506071556041";

    technet.platforms = {
        architecture.x86_64.enable = true;
        boot.uefi.enable = true;
    };
    technet.profiles.standard.enable = true;
    technet.security.clevis.enable = true;
    technet.system.journal.frequentSync.enable = true;
    technet.services.nginx.localNames = true;
    technet.profiles.desktop.enable = true;
    technet.filesystems.swap = {
        type = "zswap";
        swapfile.enable = true;
    };
    technet.services.borgServer = {
        enable = true;
        root = "/Storage/Backups";
    };

    technet.services.xBackups.agent = {
        enable = true;
        url = "wss://backups.heimdall.technet/api/agent";
    };

}
