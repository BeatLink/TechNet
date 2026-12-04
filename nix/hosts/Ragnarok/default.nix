# Ragnarok: the backup server

{
    imports = [
        ../../0-common
        ../../1-backup-server
    ];

    networking.hostName = "Ragnarok";

    technet.platforms = {
        architecture.x86_64.enable = true;
        boot.uefi.enable = true;
    };
    technet.profiles.standard.enable = true;
    technet.profiles.desktop.enable = true;

    technet.host = {
        lanAddress = "192.168.0.7";
        wireguardAddress = "10.100.100.6";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIInjkzjQG+KUcN1roAomyDKJiJLaHbiKBd46GjSBTbi1";
        sshInitrdHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINtSfkBwSLxZxsjO/cvDpeY6j3DA95qOMsapWBAjv2hu";
        sshAliases = true;
    };
}
