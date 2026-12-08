# aarch64: a 64-bit ARM machine

{ config, lib, ... }:
{
    options.technet.platforms.architecture.aarch64.enable =
        lib.mkEnableOption "the aarch64 architecture platform";

    config = lib.mkIf config.technet.platforms.architecture.aarch64.enable {
        nixpkgs.hostPlatform = "aarch64-linux";
    };
}
