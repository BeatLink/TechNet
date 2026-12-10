# Freya: the Google Glass, on TechNet's encrypted btrfs root (stage B): the Glass flake's kexec loader boots a NixOS initrd that joins Wi-Fi and
# unlocks the root through tang. See README.md for the stages and the install.

{
    config,
    inputs,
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

    # X-DE's shell (WebKit) needs fontconfig and Noto Sans; only that family of Noto, plus colour emoji
    fonts = {
        fontconfig.enable = true;
        packages = [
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

        security.sops.directory = "7-freya";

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
