# Thor: the PinePhone

{ pkgs, ... }:
{
    imports = [
        ./identity.nix
        ../../5-phone
    ];

    networking.hostName = "Thor";
    system.stateVersion = "25.05"; # Don't change unless reinstalled

    environment.systemPackages = [
        pkgs.wl-clipboard # Command line clipboard access for the session, which windowless programs shell out to
    ];

    technet.services.xNix.agent.enable = true;
    services.x-nix-agent.switchCommands = {
        healthCommands.shell = "systemctl is-active --quiet x-de.service || systemctl is-active --quiet phosh.service";
        postSwitch.shell = "systemctl is-active -q x-de.service || systemctl is-active -q phosh.service || (systemctl restart x-de.service || systemctl restart phosh.service)";
    };
    technet.services.xMonitor.agent.enable = true;
    technet.profiles.standard.enable = true;
    disko.devices.disk.root-drive.device = "/dev/disk/by-id/mmc-ASTCXX_0xd1002721";

    technet.phone = {
        enable = true;
        shell = "phosh";
    };
    technet.security.clevis = {
        enable = true;
        tangConnectTimeout = 2;
    };
    technet.filesystems.data = {
        backend = "btrfs-luks";
        device = "/dev/disk/by-partuuid/06625445-3637-49aa-bc36-f3a301616e0b"; # Its partlabel still reads zfs-data-partition
        discard = true;
        deviceTimeout = "10s"; # The SD card is removable, so its absence costs 10s of boot rather than 90
    };
    technet.filesystems.root.backend = "btrfs-luks"; # Its Cortex-A53 cores have aes/pmull that OpenZFS never reaches; see nix/5-phone/1-system/root-drive-disko.nix
    technet.profiles.desktop.enable = true;
    technet.networking.networkManager.enable = true;
    technet.networking.wireguard.networkManager.enable = true;
    technet.media.codecs.enable = true;
    technet.boot.systemdBoot.enable = true;
    technet.platforms = {
        architecture.aarch64.enable = true;
        devices.pinephone.enable = true;
    };
    technet.hardware.smartd.enable = false; # The eMMC and SD card expose no SMART, and smartd exits rather than start with zero devices registered

}
