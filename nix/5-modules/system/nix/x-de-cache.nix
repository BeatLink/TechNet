# X-DE Cache #########################################################################################################################################
#
# The binary caches X-DE's CI publishes its aarch64 and armv7l builds to, so a host that builds Thor or Freya fetches X-DE and its WPE-Node window host
# instead of compiling them.
#

{ config, lib, ... }:
{
    options.technet.system.nix.xDeCache.enable =
        lib.mkEnableOption "substituting from X-DE's release-hosted aarch64 and armv7l binary caches";

    config = lib.mkIf config.technet.system.nix.xDeCache.enable {
        nix.settings = {
            # Last (50): they hold only X-DE's own paths, so other builds should find theirs before asking them
            extra-substituters = [
                "https://github.com/x-tech-laboratories/X-DE/releases/download/nix-cache-aarch64?priority=50"
                "https://github.com/x-tech-laboratories/X-DE/releases/download/nix-cache-armv7l?priority=50" # Freya's session (x-de-armv7l)
            ];
            extra-trusted-public-keys = [ "x-de-1:oxDooILAYlomMj4pXLlWIdfgqAiMIY6PsXhJR6bmZao=" ];
        };
    };
}
