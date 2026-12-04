# Heimdall: the home server

{ inputs, ... }:
{
    imports = [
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

    technet.host = {
        lanAddress = "192.168.0.2";
        wireguardAddress = "10.100.100.1";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICBUbcOarWmNGo5LRtmpx8Tr7cW3nNO6UvfwMdv/qoMc";
        sshInitrdHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJoZQ1rR5JCvRHw0PykObtYgoEIonLL/vaomPc3qscGF";
        sshAliases = true;
    };
}
