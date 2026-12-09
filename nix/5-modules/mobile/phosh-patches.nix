# Phosh patches ######################################################################################################################################
#
# Local fixes to nixpkgs' phosh: the startup-timeout use-after-free, launches losing their pid, and the lock screen keeping the orientation lock.
#

{ config, lib, ... }:
{
    config = lib.mkIf config.technet.phone.enable {
        nixpkgs.overlays = [
            (_: prev: {
                phosh = prev.phosh.overrideAttrs (old: {
                    patches = (old.patches or [ ]) ++ [
                        ./patches/phosh-startup-timeout-uaf.patch
                        ./patches/phosh-startup-keep-pid.patch
                        ./patches/phosh-lockscreen-keeps-orientation-lock.patch
                    ];
                });
            })
        ];
    };
}
