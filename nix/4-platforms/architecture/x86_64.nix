# x86_64: a 64-bit Intel or AMD machine

{ config, lib, ... }:
{
    options.technet.platforms.architecture.x86_64.enable =
        lib.mkEnableOption "the x86_64 architecture platform";

    config = lib.mkIf config.technet.platforms.architecture.x86_64.enable {
        nixpkgs.hostPlatform = "x86_64-linux";
    };
}
