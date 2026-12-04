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

    technet.profiles.standard.enable = true;
    nixpkgs.hostPlatform = "x86_64-linux";
}
