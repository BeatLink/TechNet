# X-DE Cache #########################################################################################################################################
#
# The binary cache X-DE's CI publishes its aarch64 builds to, so a host that builds Thor fetches X-DE and its WPE-Node window host instead of compiling them.
#

{ config, lib, ... }:
{
    options.technet.system.nix.xDeCache.enable =
        lib.mkEnableOption "substituting from X-DE's release-hosted aarch64 binary cache";

    config = lib.mkIf config.technet.system.nix.xDeCache.enable {
        nix.settings = {
            # Last (50): it holds only aarch64 paths, so other builds should find theirs before asking it
            extra-substituters = [ "https://github.com/x-tech-laboratories/X-DE/releases/download/nix-cache-aarch64?priority=50" ];
            extra-trusted-public-keys = [ "x-de-1:oxDooILAYlomMj4pXLlWIdfgqAiMIY6PsXhJR6bmZao=" ];
        };
    };
}
