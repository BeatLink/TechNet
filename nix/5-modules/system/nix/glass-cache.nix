# Glass Cache ########################################################################################################################################
#
# The armv7l binary cache glass-xe-nixos's CI publishes, so a host that builds Freya fetches the Glass's packages instead of cross-compiling them.
#

{ config, lib, ... }:
{
    options.technet.system.nix.glassCache.enable = lib.mkEnableOption "substituting from glass-xe-nixos's release-hosted binary cache";

    config = lib.mkIf config.technet.system.nix.glassCache.enable {
        nix.settings = {
            # After cache.nixos.org (40) and before the other release caches (50), so an armv7l path is looked up here first; GitHub rate-limits the lookups
            extra-substituters = map (n: "https://github.com/BeatLink/glass-xe-nixos/releases/download/nix-cache-${toString n}?priority=45") [ 0 1 2 3 ];
            extra-trusted-public-keys = [ "glass-xe-nixos-1:2fyvVEsnigY3ED7X290k8NmeauXgddy/F/AK8yQqhRk=" ];
            # A burst of parallel requests makes GitHub drop every connection from the network's address for minutes. Over HTTP/2 a
            # connection carries many requests at once, so the connection limit only limits requests with HTTP/1.1
            http-connections = 4;
            http2 = false;
        };
    };
}
