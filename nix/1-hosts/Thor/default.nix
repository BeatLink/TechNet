# Thor: the PinePhone

{ config, pkgs, ... }:
{
    imports = [
        ./identity.nix
        ./waypipe-apps
    ];

    networking.hostName = "Thor";
    system.stateVersion = "25.05"; # Don't change unless reinstalled

    disko.devices.disk.root-drive.device = "/dev/disk/by-id/mmc-ASTCXX_0xd1002721";

    environment.systemPackages = [
        pkgs.wl-clipboard # Command line clipboard access for the session, which windowless programs shell out to
    ];

    sops.secrets.beatlink_hashed_password_phone = {
        sopsFile = "${config.technet.security.sops.path}/users.yaml";
        neededForUsers = true;
    };
    users.users.beatlink.hashedPasswordFile = config.sops.secrets.beatlink_hashed_password_phone.path;

    services.x-nix-agent.switchCommands = {
        healthCommands.shell = "systemctl is-active --quiet x-de.service || systemctl is-active --quiet phosh.service";
        postSwitch.shell = "systemctl is-active -q x-de.service || systemctl is-active -q phosh.service || (systemctl restart x-de.service || systemctl restart phosh.service)";
    };

    technet = {
        platforms = {
            architecture.aarch64.enable = true;
            devices.pinephone.enable = true;
        };

        profiles = {
            standard.enable = true;
            mobile.enable = true;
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
