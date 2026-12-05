# Heimdall: the home server

{ config, inputs, ... }:
{
    imports = [
        ./identity.nix
        ./syncthing.nix
        ./storage-dependents.nix
        inputs.arion.nixosModules.arion
        inputs.blockurl.nixosModules.blockurl
        inputs.gmusicbrowser.nixosModules.default
        inputs.calibre-web-nextgen.nixosModules.default
        inputs.lnxlink.nixosModules.default
        ../../2-server
    ];

    networking = {
        hostName = "Heimdall";
        hostId = "e5aa3553"; # ZFS records pool ownership by host ID; the pools refuse to import if it changes
    };
    disko.devices.disk.root-drive.device =
        "/dev/disk/by-id/nvme-SAMSUNG_MZALQ256HAJD-000L2_S4ULNF0NB92732";

    technet.platforms = {
        architecture.x86_64.enable = true;
        boot.uefi.enable = true;
        cpu.intel.enable = true;
        storage = {
            sata.enable = true;
            nvme.enable = true;
            usb.enable = true;
        };
    };
    technet.profiles.standard.enable = true;
    technet.security.clevis.enable = true;
    technet.filesystems = {
        root.backend = "zfs";
        data.backend = "zfs";
    };
    technet.profiles.desktop.enable = true;
    technet.services.nginx.enable = true;
    technet.networking.ethernet = {
        enable = true;
        address = "${config.technet.host.addresses.lan}/24";
        gateway = "192.168.0.1";
        metric = 1024; # Between the Thor hotspot's 100 and home Wi-Fi's 2048, so wifi-failover's route wins
    };
    technet.networking.wireguard.networkd = {
        enable = true;
        probe.address = "192.168.0.1";
        reconfigureLinks = [
            "lan0"
            "wireguard0"
        ];
        relay.uplinks = [
            "lan0"
            "wlp2s0"
        ];
    };
    technet.media.codecs.enable = true; # Decodes the webcam stream
    technet.apps.valent.enable = true; # Also the copy Thor displays over waypipe
    technet.apps.shell.atuin.server.enable = true;

    # Heimdall runs the X-Backups server itself, so its agent takes the short way round rather than depending on WireGuard being up
    technet.services.piHole.enable = true;
    technet.services.esphome.enable = true;
    technet.services.xNix.agent = {
        enable = true;
        url = "ws://127.0.0.1:7720/api/agent";
    };
    services.x-nix-agent.switchCommands = {
        preSwitchChecks.boot-space = "test \"$(df --output=pcent /boot | tail -1 | tr -dc 0-9)\" -lt 90";
        healthCommands = {
            nginx = "systemctl is-active --quiet nginx.service";
            atticd = "systemctl is-active --quiet atticd.service";
        };
    };
    technet.services.xMonitor.agent = {
        enable = true;
        url = "ws://127.0.0.1:9611/api/agent/ws"; # Heimdall runs the X-Monitor server itself, so its agent doesn't depend on WireGuard being up
    };
    technet.services.nginx.vhosts.esphome = {
        domain = "esphome.heimdall.technet";
        inherit (config.technet.services.esphome) port;
    };
    technet.services.borgServer.enable = true;
    technet.services.nginx.vhosts.pi-hole = {
        domain = "pi-hole.heimdall.technet";
        port = config.technet.services.piHole.webPort;
    };

    technet.services.xBackups.server.enable = true;
    technet.services.nginx.vhosts.x-backups = {
        domain = "backups.heimdall.technet";
        inherit (config.technet.services.xBackups.server) port;
    };

    technet.services.xBackups.source = {
        enable = true;
        groupReadable = [ "on-disk" ];
    };
    technet.services.xBackups.agent = {
        enable = true;
        url = "ws://127.0.0.1:7710/api/agent";
    };

}
