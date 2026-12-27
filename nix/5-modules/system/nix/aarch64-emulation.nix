# Aarch64 Emulation ##################################################################################################################################
#
# Builds the aarch64 hosts' closures under qemu user emulation. The interpreter is the static one: it is already in the upstream cache where the
# full qemu closure is a larger pull, and it stays reachable from a chroot, so nixos-install --root can run aarch64 builders.
#

{ config, lib, ... }:
{
    options.technet.system.nix.aarch64Emulation.enable =
        lib.mkEnableOption "building aarch64-linux derivations under qemu emulation";

    config = lib.mkIf config.technet.system.nix.aarch64Emulation.enable {
        # TEMPORARY: static gnutls does not build and takes 9GB per link; remove once nixos-unstable has NixOS/nixpkgs#607815.
        nixpkgs.overlays = [
            (_: prev: {
                qemu-user =
                    if !prev.stdenv.hostPlatform.isStatic then
                        prev.qemu-user
                    else
                        (prev.qemu-user.override { gnutls = null; }).overrideAttrs (old: {
                            configureFlags = map (
                                flag: if flag == "--enable-gnutls" then "--disable-gnutls" else flag
                            ) old.configureFlags;
                        });
            })
        ];

        boot.binfmt = {
            emulatedSystems = [ "aarch64-linux" ];
            preferStaticEmulators = true;
        };
    };
}
