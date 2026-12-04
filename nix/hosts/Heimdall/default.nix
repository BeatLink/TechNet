# Heimdall: the home server

{ inputs, ... }:
{
    imports = [
        inputs.arion.nixosModules.arion
        inputs.blockurl.nixosModules.blockurl
        inputs.gmusicbrowser.nixosModules.default
        inputs.calibre-web-nextgen.nixosModules.default
        inputs.lnxlink.nixosModules.default
        ../../platforms/baremetal-uefi
        ../../0-common
        ../../2-server
    ];

    technet.profiles.standard.enable = true;
    technet.profiles.desktop.enable = true;
    nixpkgs.hostPlatform = "x86_64-linux";

    technet.host = {
        lanAddress = "192.168.0.2";
        wireguardAddress = "10.100.100.1";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICBUbcOarWmNGo5LRtmpx8Tr7cW3nNO6UvfwMdv/qoMc";
        sshInitrdHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJoZQ1rR5JCvRHw0PykObtYgoEIonLL/vaomPc3qscGF";
        sshAliases = true;
    };
}
