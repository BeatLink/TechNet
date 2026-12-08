# Rock64: the spare ARM board, kept buildable but not deployed

{
    imports = [
        ./hardware.nix
    ];

    networking.hostName = "Rock64";
    system.stateVersion = "25.05"; # Don't change unless reinstalled

    # Three of the four cores, and one job at a time: a build large enough to use them all goes IO-bound against 2GB of RAM long before it runs out
    # of CPU.
    nix.settings = {
        cores = 3;
        max-jobs = 1;
    };

    # btrfs on LUKS rather than a ZFS pool: the A53 has aes and pmull, but OpenZFS carries its own crypto and never calls the kernel crypto API, so its
    # AES-GCM runs as generic C and took 53% of this board's CPU. dm-crypt does reach the instructions -- `cryptsetup benchmark` here reads aes-xts-256
    # at 142/92 MiB/s where aes-cbc manages 31 on the same run.
    disko.devices.disk.root-drive = {
        # A placeholder: set this to the by-id path of the drive the board gets before installing
        device = "/dev/disk/by-id/rock64-root-drive-not-chosen";
        # The shared layout is the ESP then a container sized to the remainder; disko places the ESP at priority 1000 and a 100% partition at 9001, so this sits between.
        content.partitions.swap = {
            priority = 2000;
            size = "16G";
            content = {
                type = "swap";
                randomEncryption = true; # A fresh dm-crypt key every boot: nothing to store or unlock, and the kernel line already carries nohibernate
            };
        };
    };

    technet = {
        platforms = {
            architecture.aarch64.enable = true;
            boards.rock64.enable = true;
        };

        profiles = {
            standard.enable = true;
            desktop.enable = true;
        };

        security.sops.directory = "6-rock64";
        boot.systemdBoot.enable = true;
        hardware.redistributableFirmware.enable = false;
        networking.ethernet.enable = true; # Not a WireGuard peer: it has no key and no address in the tunnel

        system = {
            journal.frequentSync.enable = true;
            watchdog.enable = true;
            lockupPanic.enable = true;
            memoryTrail.enable = true;
        };

        filesystems = {
            root.backend = "btrfs-luks";
            swap.type = "zswap"; # In front of the encrypted swap partition above
        };
    };
}
