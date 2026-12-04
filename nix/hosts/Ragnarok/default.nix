# Ragnarok: the backup server

{
    imports = [
        ../../platforms/baremetal-uefi
        ../../0-common
        ../../1-backup-server
    ];

    technet.profiles.standard.enable = true;
    technet.profiles.desktop.enable = true;
    nixpkgs.hostPlatform = "x86_64-linux";

    technet.host = {
        lanAddress = "192.168.0.7";
        wireguardAddress = "10.100.100.6";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIInjkzjQG+KUcN1roAomyDKJiJLaHbiKBd46GjSBTbi1";
        sshInitrdHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINtSfkBwSLxZxsjO/cvDpeY6j3DA95qOMsapWBAjv2hu";
        sshAliases = true;
    };
}
