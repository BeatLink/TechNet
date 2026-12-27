# Ragnarok: the backup server

{ config, ... }:
{
    imports = [
        ./identity.nix
        ./hardware.nix
    ];

    networking = {
        hostName = "Ragnarok";
        firewall.checkReversePath = false; # Kept as it was when the common firewall set it fleet-wide; untested here with the check on
    };
    system.stateVersion = "25.05"; # Don't change unless reinstalled

    disko.devices.disk.root-drive.device = "/dev/disk/by-id/ata-Dogfish_SSD_64GB_5E56255506071556041";

    technet = {
        platforms.devices.thinkcentreM710q.enable = true;

        profiles = {
            standard.enable = true;
            server.enable = true;
            desktop.enable = true;
        };

        security.sops.directory = "1-backup-server";

        # btrfs on LUKS is a leftover from the Rock64 this host first ran on; x86 would be as fast on ZFS, but switching means a reformat
        filesystems = {
            root.backend = "btrfs-luks";
            data = {
                backend = "btrfs-luks";
                device = "/dev/disk/by-partuuid/aab1ed81-fd80-4196-a297-cb29997c6c74";
                deviceTimeout = "90s"; # Waits on the clevis unlock, not the disk, and that takes ~35s here
            };
            swap = {
                type = "zswap";
                swapfile.enable = true;
            };
            storage = {
                deferTmpfiles.enable = true;
                files.enable = false; # Backups only; Ragnarok holds no synced files
            };
        };

        system = {
            journal.frequentSync.enable = true;
            watchdog = {
                enable = true;
                panic = true;
                hardwareDriver = "intel_oc_wdt"; # The M710q's iTCO_wdt loads but its countdown stays stuck
            };
            lockupPanic = {
                enable = true;
                hungTask = "log";
            };
            memoryTrail.enable = true;
        };

        hardware.spinningDisks = {
            bfq.enable = true;
            writeCacheOff.enable = true;
        };

        networking = {
            ethernet = {
                initrdWaitOnline = true;
                wakeOnLan = true;
                assignMac = config.technet.host.addresses.mac; # The NIC's own MAC is also Heimdall's, and two of one MAC on a LAN break both
            };
            initrdClock.enable = true;
        };

        services = {
            nginx.localNames = true;
            piHole.client.enable = true;
            borgServer = {
                enable = true;
                root = "/Storage/Backups";
            };
            xBackups.agent.url = "wss://backups.heimdall.technet/api/agent";
            xControl.enable = true;
        };
    };
}
