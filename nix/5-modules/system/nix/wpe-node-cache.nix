# WPE-Node Cache #####################################################################################################################################
#
# The binary cache WPE-Node's CI publishes its WPE WebKit builds to, so a host that builds WPE-Node fetches them instead of compiling WebKit.
#

{ config, lib, ... }:
{
    options.technet.system.nix.wpeNodeCache.enable =
        lib.mkEnableOption "substituting from WPE-Node's release-hosted binary cache";

    config = lib.mkIf config.technet.system.nix.wpeNodeCache.enable {
        nix.settings = {
            extra-substituters = [
                "https://github.com/WPE-Node/wpe-node/releases/download/nix-cache?priority=50" # Behind cache.nixos.org, Attic and the Glass cache: GitHub rate-limits lookups
                "https://github.com/WPE-Node/wpe-node/releases/download/nix-cache-armv7l?priority=50" # Its armv7l builds, Freya's Node.js among them
                "https://github.com/WPE-Node/wpe-node/releases/download/nix-cache-armv7l-media?priority=50" # The media libraries its armv7l WebKit needs
            ];
            extra-trusted-public-keys = [ "wpe-node-1:pF0NnI4/p/bLlYNRqxS3brafH5XasCEh8PA/WUTjO7c=" ];
        };
    };
}
