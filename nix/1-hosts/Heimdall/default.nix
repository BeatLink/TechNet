# Heimdall: the home server

{ config, inputs, ... }:
{
    imports = [
        ./identity.nix
        inputs.arion.nixosModules.arion
        inputs.blockurl.nixosModules.blockurl
        inputs.gmusicbrowser.nixosModules.default
        inputs.calibre-web-nextgen.nixosModules.default
        inputs.lnxlink.nixosModules.default
        ../../0-common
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
    };
    technet.profiles.standard.enable = true;
    technet.profiles.desktop.enable = true;
    technet.services.nginx.enable = true;

    # Heimdall runs the X-Backups server itself, so its agent takes the short way round rather than depending on WireGuard being up
    technet.services.piHole.enable = true;
    technet.services.esphome.enable = true;
    nginx-vhosts.esphome = {
        domain = "esphome.heimdall.technet";
        inherit (config.technet.services.esphome) port;
    };
    technet.services.borgServer.enable = true;
    nginx-vhosts.pi-hole = {
        domain = "pi-hole.heimdall.technet";
        port = config.technet.services.piHole.webPort;
    };

    technet.services.xBackups.server.enable = true;
    nginx-vhosts.x-backups = {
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
