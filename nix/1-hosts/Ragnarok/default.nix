# Ragnarok: the backup server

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
        platforms = {
            architecture.x86_64.enable = true;
            boot.uefi.enable = true;
            cpu.intel.enable = true;
            gpu.intel.enable = true;
            network.realtekEthernet.enable = true;
            storage.sata.enable = true;
        };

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
            };
            lockupPanic = {
                enable = true;
                hungTask = "log";
            };
            memoryTrail.enable = true;
        };

        hardware = {
            spinningDisks = {
                bfq.enable = true; # Lets Syncthing's low IOWeight yield the backup drive to borg
                writeCacheOff.enable = true;
            };
            lidClosedServer.enable = true;
        };

        networking.ethernet.initrdWaitOnline = true;

        desktop.mediaKiosk.enable = true;

        services = {
            authelia.portal.enable = true;
            nginx = {
                localNames = true;
                vhosts = {
                    ir-blaster.authelia = true;
                    ir-learn.authelia = true;
                    jellyfin.authelia = true;
                    dispatcharr.authelia = true;
                };
            };
            piHole.client.enable = true;
            irBlaster = {
                enable = true;
                device = "/dev/serial/by-id/usb-1a86_USB_Serial-if00-port0";
            };
            borgServer = {
                enable = true;
                root = "/Storage/Backups";
            };
            xBackups.agent.url = "wss://backups.heimdall.technet/api/agent";
            xControl.enable = true;
            jellyfin = {
                enable = true;
                openFirewall = true;
            };
            dispatcharr.enable = true;
        };
    };
}
