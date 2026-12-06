# Ragnarok: the backup server

{ config, ... }:
{
    imports = [
        ./identity.nix
        ./syncthing.nix
        ./hardware.nix
    ];

    networking.hostName = "Ragnarok";
    system.stateVersion = "25.05"; # Don't change unless reinstalled
    technet.security.sops.directory = "1-backup-server";

    technet.services.xNix.agent.enable = true;
    technet.services.xMonitor.agent.enable = true;

    # btrfs on LUKS is a leftover from the Rock64 this host first ran on; x86 would be as fast on ZFS, but switching means a reformat
    technet.filesystems = {
        root.backend = "btrfs-luks";
        data = {
            backend = "btrfs-luks";
            device = "/dev/disk/by-partuuid/b701e0a4-fa98-467d-afd6-36cbca0f0737";
            deviceTimeout = "90s"; # Waits on the clevis unlock, not the disk, and that takes ~35s here
        };
        storage = {
            deferTmpfiles.enable = true;
            dependents = [
                "syncthing"
                "syncthing-init"
            ]
            ++ map (name: "borgbackup-repo-${name}") (builtins.attrNames config.services.borgbackup.repos);
        };
    };
    technet.system = {
        watchdog = {
            enable = true;
            panic = true;
        };
        lockupPanic = {
            enable = true;
            hungTask = "log";
        };
        memoryTrail.enable = true;
    };
    technet.hardware = {
        spinningDisks = {
            bfq.enable = true; # Lets Syncthing's low IOWeight yield the backup drive to borg
            writeCacheOff.enable = true;
        };
        lidClosedServer.enable = true;
    };
    disko.devices.disk.root-drive.device = "/dev/disk/by-id/ata-Dogfish_SSD_64GB_5E56255506071556041";

    technet.platforms = {
        architecture.x86_64.enable = true;
        boot.uefi.enable = true;
        cpu.intel.enable = true;
        storage.sata.enable = true;
    };
    technet.profiles.standard.enable = true;
    technet.security.clevis.enable = true;
    technet.system.journal.frequentSync.enable = true;
    technet.services.nginx.localNames = true;
    technet.networking = {
        ethernet = {
            enable = true;
            initrdWaitOnline = true;
        };
        wireguard.networkd.enable = true;
    };
    technet.services.piHole.client.enable = true;
    networking.firewall.checkReversePath = false; # Kept as it was when the common firewall set it fleet-wide; untested here with the check on
    technet.profiles.desktop.enable = true;
    technet.filesystems.swap = {
        type = "zswap";
        swapfile.enable = true;
    };
    technet.services.irBlaster = {
        enable = true;
        device = "/dev/serial/by-id/usb-1a86_USB_Serial-if00-port0";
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
