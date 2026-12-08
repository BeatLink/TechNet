# armv7l: a 32-bit ARM board, cross-built on an x86_64 builder because no armv7 builder or binary cache exists

{ config, lib, ... }:
{
    options.technet.platforms.architecture.armv7l.enable =
        lib.mkEnableOption "the armv7l (32-bit ARM, hard float) architecture platform";

    config = lib.mkIf config.technet.platforms.architecture.armv7l.enable {
        nixpkgs = {
            hostPlatform = lib.systems.examples.armv7l-hf-multiplatform;
            buildPlatform = "x86_64-linux";
        };
    };
}
