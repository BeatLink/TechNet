# Odin: the laptop

{ config, inputs, ... }:
{
    imports = [
        ./identity.nix
        inputs.halon.nixosModules.halon
        inputs.nixos-hardware.nixosModules.lenovo-ideapad-15ach6
        ../../3-laptop
    ];

    networking.hostName = "Odin";
    system.stateVersion = "24.05"; # Don't change unless reinstalled

    # Aarch64 builds are emulated here rather than sent to an ARM board: the Rock64 measured 1053s against Odin's 691s for the same package --
    # three A53 cores and 2GB of RAM lose to twelve Zen 3 threads even at a 10-20x emulation penalty.
    technet.system.nix.aarch64Emulation.enable = true;
    nix.distributedBuilds = false;

    technet.platforms = {
        architecture.x86_64.enable = true;
        boot.uefi.enable = true;
        cpu.amd.enable = true;
        storage.nvme.enable = true;
    };
    technet.profiles.standard.enable = true;
    technet.services.nginx.localNames = true;
    technet.filesystems = {
        root.backend = "zfs";
        data.backend = "zfs";
    };
    technet.profiles.desktop.enable = true;
    technet.desktop.appSlices.enable = true;
    technet.networking.networkManager.enable = true;
    technet.networking.wireguard.networkManager.enable = true;
    technet.networking.bluetooth = {
        enable = true;
        pairing.enable = true;
    };
    technet.media.codecs.enable = true;

    technet.services.xBackups.source.enable = true;
    technet.apps.firefox.enable = true;
    technet.apps.valent.enable = true;
    technet.system.nix.wpeNodeCache.enable = true;
    technet.apps.system.nixtool = {
        enable = true;
        hosts = [
            "Odin"
            "Heimdall"
            "Ragnarok"
            "Thor"
        ];
        values.TOWBOOT_REPO = "/Storage/Files/Projects/Coding/Pinephone/Tow-Boot";
    };
    technet.services.xNix.agent.enable = true;
    # Deploys from GitHub by itself once Heimdall has been gone half a day; only the laptop can evaluate the flake in reasonable time.
    services.x-nix-agent.pull = {
        enable = true;
        remotes = [
            {
                url = "https://github.com/BeatLink/TechNet.git";
                branch = "main";
            }
        ];
        after = "12h";
        configuration = config.networking.hostName;
        rebuildArgs = [ "--no-write-lock-file" ];
        allowedSignersFile = ../../6-lib/allowed-signers;
    };
    technet.services.xMonitor.agent = {
        enable = true;
        desktop.enable = true;
    };
    technet.services.xBackups.agent = {
        enable = true;
        url = "wss://backups.heimdall.technet/api/agent";
    };
    technet.services.lnxlink = {
        enable = true;
        mode = "user";
        mqtt = {
            server = "mqtt.heimdall.technet";
            port = 8883;
            tls = true;
        };
        updateInterval = 5;
        exclude = [
            "brightness" # Its DDC/CI poll over the AMD i2c buses blanks the LG HDMI monitor on every update_interval
            "gpu"
            "speech_recognition"
            "webcam"
        ];
    };

    networking.networkmanager.ensureProfiles.profiles = {
        "TechNet Wi-Fi".ipv4 = {
            method = "manual";
            addresses = "${config.technet.host.addresses.lan}/24";
            gateway = "192.168.0.1"; # Static addressing runs no DHCP, so without this nothing gives the main table a default route.
        };
        "TechNet WireGuard (Split Tunnel)".ipv4.addresses = "${config.technet.host.addresses.wireguard}/24";
        "TechNet WireGuard (Full Tunnel)".ipv4.addresses = "${config.technet.host.addresses.wireguard}/24";
    };

    home-manager.sharedModules = [
        inputs.xdg-autostart.homeManagerModules.xdg-autostart
        inputs.gmusicbrowser.homeManagerModules.gmusicbrowser
        inputs.linux-sidebar.homeManagerModules.default
        inputs.halon.homeManagerModules.halon
        inputs.nemo-trilium.homeManagerModules.default
    ];
}
