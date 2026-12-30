# Freya: the Google Glass, on TechNet's encrypted btrfs root (stage B): the Glass flake's kexec loader boots a NixOS initrd that joins Wi-Fi and
# unlocks the root through tang. See README.md for the stages and the install.

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
{
    imports = [
        ./identity.nix
        inputs.glass.nixosModules.default
        inputs.glass.nixosModules.base
        inputs.glass.nixosModules.usbGadget
        inputs.glass.nixosModules.showcase
    ];

    networking.hostName = "Freya";
    system.stateVersion = "26.05"; # Don't change unless reinstalled

    # Sleep after 5 minutes idle and 10 s after being taken off
    glass = {
        sleep = {
            idle = 300;
            whenRemoved = 10;
        };
        batteryLog.enable = true;

        # Stage B (technet.platforms.devices.glassXe.encryptedRoot): the kexec loader, and Wi-Fi in its initrd so clevis reaches tang; the
        # passphrase fallback is the initrd sshd on the same link
        boot.loader = "kexec";
        initrd.wifi = {
            enable = true;
            configFile = config.sops.templates."wpa_supplicant-initrd.conf".path;
        };
    };

    # X-DE is the display's session: WPE-Node draws straight to the display (WPE's DRM backend), one fullscreen app at a time. Its packages
    # come from X-DE's and WPE-Node's armv7l caches (Heimdall's xDeCache and wpeNodeCache).
    services.x-de = {
        enable = true;
        device = "glass";
        user = "beatlink";
        # X-Pad's x-de package is the same for every processor, so the Glass takes the aarch64 build that X-Pad's cache holds.
        apps = [ "${inputs.x-pad.packages.aarch64-linux.x-de}/bin/x-pad-desktop" ];
    };

    # glass-showcase stays installed but no longer starts at boot; `systemctl start glass-showcase` takes the display back from X-DE
    systemd.services.glass-showcase = {
        wantedBy = lib.mkForce [ ];
        conflicts = [ "x-de.service" ];
    };

    systemd.services.x-de = {
        environment = {
            # WPE's libgbm (a newer Mesa) loads its backend from gbm/dri_gbm.so, which the Glass's SGX Mesa doesn't ship; the SGX Mesa's own libgbm
            # loads the SGX driver
            LD_LIBRARY_PATH = "/run/opengl-driver/lib";
            NODE_EXTRA_CA_CERTS = "/etc/ssl/certs/ca-certificates.crt"; # The system bundle, which carries the TechNet root CA
        };
        # WPE's page flips fail while the display is powered off, so the session starts with it on (as root: the session runs as the user)
        serviceConfig.ExecStartPre = [ "+${pkgs.runtimeShell} -c 'echo 0 > /sys/class/graphics/fb0/blank'" ];
    };

    # Kept through the wipe of /home at every boot
    home-manager.users.beatlink.home.persistence."/persistent".directories = [
        ".config/x-de" # The shell's settings
        ".config/x-pad" # The copy of the pad and the keys it is linked with
        ".local/share/x-pad" # WebKit's storage for X-Pad
    ];

    # X-DE's shell (WebKit) needs fontconfig and Noto Sans; only that family of Noto, plus colour emoji (X-DE's module would add all of Noto)
    fonts = {
        fontconfig.enable = true;
        packages = lib.mkForce [
            (pkgs.noto-fonts.override { variants = [ "NotoSans" ]; })
            pkgs.noto-fonts-color-emoji
        ];
    };

    technet = {
        platforms = {
            architecture.armv7l.enable = true;
            devices.glassXe = {
                enable = true;
                encryptedRoot = true;
            };
        };
        profiles.minimal.enable = true;

        security = {
            sops.directory = "7-freya";
            certs.enable = true;
        };

        filesystems.swap.type = "zram";

        networking = {
            wireguard.networkd.enable = true;
            networkManager.enable = true;
        };

        services = {
            xNix.agent.enable = true;
            xBackups.agent = {
                enable = true;
                url = "wss://backups.heimdall.technet/api/agent";
            };
            xMonitor.agent.enable = true;
        };
    };
}
