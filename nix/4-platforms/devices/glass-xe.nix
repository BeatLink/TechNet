# Google Glass Explorer Edition: BCM4330 2.4 GHz Wi-Fi, sleep, and power button, on one of two storage layouts:
#   stage A: the Glass flake's stage 1 on the /data/nixos layout (no initrd, disko or impermanence)
#   stage B (encryptedRoot): the flake's kexec loader boots a NixOS initrd that joins Wi-Fi, unlocks a LUKS btrfs root through tang (or a passphrase
#            over the initrd sshd) and rolls it back like the other hosts; /boot and the root are partitions nixos-boot and nixos-root in userdata

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.platforms.devices.glassXe;
in
{
    options.technet.platforms.devices.glassXe = {
        enable = lib.mkEnableOption "the Google Glass Explorer Edition device platform";
        encryptedRoot = lib.mkEnableOption "stage B: the kexec loader with a LUKS btrfs root, unlocked over Wi-Fi in the initrd";
    };

    config = lib.mkIf cfg.enable (lib.mkMerge [ {
        # The X-Nix agent fetches and activates systems from the cache, which the Glass flake's own image leaves out
        nix.enable = true;

        # Built on the Glass flake's nixpkgs, not TechNet's (nixpkgs.nix), so the registry and NIX_PATH name that one
        nix = {
            registry.nixpkgs.to = lib.mkForce {
                type = "path";
                path = pkgs.path;
            };
            nixPath = lib.mkForce [ "nixpkgs=${pkgs.path}" ];
        };

        nixpkgs.overlays = [
            (final: prev: {
                # Built from source when cross-compiling, with ImageMagick and its codecs; the fonts are the same on every platform
                # (buildPackages carries this overlay too, so only the cross package set takes it from there)
                noto-fonts-color-emoji =
                    if prev.stdenv.hostPlatform.isArmv7 then final.buildPackages.noto-fonts-color-emoji else prev.noto-fonts-color-emoji;
                # asciidoc (a Python application) is not spliced when cross-compiling, so luksmeta's man pages built it for armv7l, and
                # with it LilyPond, TeX Live and Inkscape
                luksmeta = prev.luksmeta.override { asciidoc = final.buildPackages.asciidoc; };
                # clevis sets strictDeps = false and lists no bash, so patchShebangs points its scripts at the build machine's bash; the
                # initrd's clevis-luks-askpass then fails with "bad interpreter" and tang never unlocks the root
                clevis =
                    if !prev.stdenv.hostPlatform.isArmv7 then prev.clevis else prev.clevis.overrideAttrs (old: {
                    postFixup = (old.postFixup or "") + ''
                        find $out/bin $out/libexec -type f -exec \
                            sed -i '1s|^#! *[^ ]*-bash-[^ /]*/bin/\(ba\)\{0,1\}sh|#!${final.bashNonInteractive}/bin/bash|' {} +
                        # the build machine's bash has no -armv7l- in its store name
                        ! grep -rlE '/nix/store/[a-z0-9]{32}-bash-[0-9]' $out
                    '';
                });
                # Zig builds ncdu 2 for the build machine (native-native) and finds no soft-float glibc headers; ncdu 1 is plain C
                ncdu = prev.ncdu_1;
                # Python's pkgconfig module runs the build machine's plain pkg-config, which finds no armv7l libraries; borg takes each
                # library's prefix (include/ and lib/) from the environment instead
                borgbackup = prev.borgbackup.overridePythonAttrs (old: {
                    env =
                        (old.env or { })
                        // lib.mapAttrs
                            (
                                name: pkg:
                                toString (
                                    final.symlinkJoin {
                                        name = "${name}-prefix";
                                        paths = [
                                            (lib.getDev pkg)
                                            (lib.getLib pkg)
                                        ];
                                    }
                                )
                            )
                            {
                                BORG_OPENSSL_PREFIX = final.openssl;
                                BORG_LIBLZ4_PREFIX = final.lz4;
                                BORG_LIBZSTD_PREFIX = final.zstd;
                                BORG_LIBXXHASH_PREFIX = final.xxhash;
                                BORG_LIBACL_PREFIX = final.acl;
                            };
                });
            })
        ];

        # Neither is used on the Glass, and both are cross-built: the options manual needs git, nixos-generate-config bcachefs-tools (Rust, clang)
        documentation.nixos.enable = false;
        system.tools.nixos-generate-config.enable = false;

        # nix-index-database ships no armv7l database
        programs.nix-index.enable = lib.mkForce false;

        networking = {
            modemmanager.enable = false;
            networkmanager = {
                # usb0 is networkd's link to the build host and wireguard0 is networkd's tunnel; NetworkManager taking either drops it
                unmanaged = [
                    "usb0"
                    "wireguard0"
                ];
                # The BCM4330 has only been seen working on 2.4GHz; the home profile's default of 5GHz would leave the Glass offline
                ensureProfiles.profiles."TechNet Wi-Fi".wifi.band = "bg";
            };
        };

        services.logind.settings.Login.HandlePowerKey = "poweroff";
    }

    # Stage A ----------------------------------------------------------------------------------------------------------------------------------------
    (lib.mkIf (!cfg.encryptedRoot) {
        # No initrd: stage 1 lives in boot.img, so nothing can be appended to one
        boot.initrd = {
            network.ssh.enable = lib.mkForce false;
            secrets = lib.mkForce { };
        };

        # Must match the host key below, or sops decrypts nothing
        sops.age.sshKeyPaths = [ "/var/lib/ssh/ssh_host_ed25519_key" ];

        # No impermanence here; without this the X-Backups agent's /persistent bind mount would shadow its cache with an empty tmpfs directory
        environment.persistence."/persistent".enable = lib.mkForce false;

        # The Glass keeps its host key on /var, which lives on /data; TechNet's /persistent does not exist here
        services.openssh.hostKeys = lib.mkForce [
            {
                type = "ed25519";
                path = "/var/lib/ssh/ssh_host_ed25519_key";
            }
        ];
    })

    # Stage B ----------------------------------------------------------------------------------------------------------------------------------------
    (lib.mkIf cfg.encryptedRoot {
        # The scrub service's cancel helper is a checked Python writer, whose check runs the armv7l interpreter on the build host
        services.btrfs.autoScrub.enable = lib.mkForce false;

        # The glass.* side (kexec loader, initrd Wi-Fi from the template below) is in the host's own config: this module is loaded on every host,
        # and only one that imports the Glass flake's modules has those options

        technet = {
            filesystems = {
                root = {
                    backend = "btrfs-luks";
                    # Partitions 1-9 of the eMMC hold the bootloader and its data; userdata is split in two, never the whole disk
                    existingPartitions = {
                        boot = "/dev/disk/by-partlabel/nixos-boot";
                        root = "/dev/disk/by-partlabel/nixos-root";
                    };
                };
                impermanence.enable = true;
            };
            security.clevis = {
                enable = true;
                tangConnectTimeout = 2; # Mostly unlocked on the home Wi-Fi; elsewhere the passphrase goes in over the initrd sshd
            };
        };

        # The BCM4330 firmware, NVRAM and patch RAM came from the stock system partition, which no longer exists
        environment.persistence."/persistent".directories = [ "/var/lib/glass-firmware" ];

        # The initrd joins the home Wi-Fi only. The PSK sits unencrypted on /boot, as on Thor
        sops.secrets.technet_wifi_password.sopsFile = "${config.technet.security.sops.commonPath}/networkmanager.yaml";
        sops.templates."wpa_supplicant-initrd.conf".content = ''
            network={
                ssid="TechNet Wi-Fi"
                psk="${config.sops.placeholder.technet_wifi_password}"
            }
        '';
    })
    ]);
}
