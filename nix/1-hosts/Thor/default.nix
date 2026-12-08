# Thor: the PinePhone

{ config, ... }:
{
    imports = [
        ./identity.nix
        ./waypipe-apps
    ];

    networking.hostName = "Thor";
    system.stateVersion = "25.05"; # Don't change unless reinstalled

    disko.devices.disk.root-drive.device = "/dev/disk/by-id/mmc-ASTCXX_0xd1002721";

    technet = {
        platforms = {
            architecture.aarch64.enable = true;
            devices.pinephone.enable = true;
        };

        profiles = {
            standard.enable = true;
            mobile.enable = true;
        };

        users.beatlink.passwordSecret = {
            name = "beatlink_hashed_password_phone";
            sopsFile = "${config.technet.security.sops.path}/users.yaml";
        };

        security = {
            sops.directory = "5-phone";
            clevis = {
                enable = true;
                tangConnectTimeout = 2;
            };
        };

        filesystems = {
            root.backend = "btrfs-luks"; # Its Cortex-A53 cores have aes/pmull that OpenZFS never reaches
            data = {
                backend = "btrfs-luks";
                device = "/dev/disk/by-partuuid/06625445-3637-49aa-bc36-f3a301616e0b"; # Its partlabel still reads zfs-data-partition
                discard = true;
                deviceTimeout = "10s"; # The SD card is removable, so its absence costs 10s of boot rather than 90
            };
        };

        phone.shell = "phosh";

        services.activitywatch = {
            monitor = true;
            transport = "rsync"; # Thor is not a Syncthing peer
            serverAddress = "heimdall.technet";
        };
    };
}
