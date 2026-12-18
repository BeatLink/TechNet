# Phosh pin ##########################################################################################################################################
#
# Phosh, and phosh-mobile-settings which builds against it, come unpatched from nixpkgs-phosh, a fixed nixos-unstable revision whose aarch64 build cache.nixos.org holds, so a deploy never compiles it.
# Bump nixpkgs-phosh in flake.nix by hand, only to a revision whose aarch64-linux phosh has a narinfo on cache.nixos.org.
#

{
    config,
    lib,
    inputs,
    ...
}:
{
    config = lib.mkIf config.technet.phone.enable {
        nixpkgs.overlays = [
            (
                _: prev:
                let
                    pinned = inputs.nixpkgs-phosh.legacyPackages.${prev.stdenv.hostPlatform.system};
                in
                {
                    inherit (pinned) phosh phosh-mobile-settings;
                }
            )
        ];
    };
}
