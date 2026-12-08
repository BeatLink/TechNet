# Heimdall: the home server

{ config, inputs, ... }:
{
    imports = [
        ./identity.nix
        ./hardware.nix
        ./syncthing.nix
        ./storage-dependents.nix
        inputs.arion.nixosModules.arion
        inputs.blockurl.nixosModules.blockurl
        inputs.gmusicbrowser.nixosModules.default
        ../../2-server
    ];

    networking = {
        hostName = "Heimdall";
        hostId = "e5aa3553"; # ZFS records pool ownership by host ID; the pools refuse to import if it changes
    };
    system.stateVersion = "24.11"; # Don't change unless reinstalled

    technet.system = {
        nix = {
            aarch64Emulation.enable = true; # The nightly builds compile Thor's closure here, since the phone does not build its own
            wpeNodeCache.enable = true;
            xDeCache.enable = true;
        };
        serialConsole.enable = true;
    };

    # X-Monitor's builds run inside nix-daemon, so the daemon's own scheduling is what keeps an hours-long emulated build off the services.
    nix.daemonCPUSchedPolicy = "idle";
    nix.daemonIOSchedClass = "idle";

    # Two jobs of two threads, at most four compilers on the four cores. Since X-Nix builds every host here, the default of four jobs each using
    # every core ran sixteen rustc and cc1plus at up to 1GB apiece; on 2026-11-28 that pushed 10GB into swap and stalled the services.
    # The nightly builds of every host share the root pool with / and once filled it, so the store is collected before them (X-Nix's gc.collect_at)
    # and during them.
    nix.settings = {
        max-jobs = 2;
        cores = 2;
        min-free = 5 * 1024 * 1024 * 1024;
        max-free = 15 * 1024 * 1024 * 1024;
    };
    disko.devices.disk.root-drive.device =
        "/dev/disk/by-id/nvme-SAMSUNG_MZALQ256HAJD-000L2_S4ULNF0NB92732";

    technet.platforms = {
        architecture.x86_64.enable = true;
        boot.uefi.enable = true;
        cpu.intel.enable = true;
        gpu.intel.enable = true;
        storage = {
            sata.enable = true;
            nvme.enable = true;
            usb.enable = true;
        };
    };
    technet.profiles.standard.enable = true;
    technet.security.clevis.enable = true;
    technet.filesystems = {
        root.backend = "zfs";
        data.backend = "zfs";
        zfs.shingledDisks.enable = true;
    };
    technet.profiles.desktop.enable = true;
    technet.services.nginx.enable = true;
    technet.networking.ethernet = {
        enable = true;
        address = "${config.technet.host.addresses.lan}/24";
        gateway = "192.168.0.1";
        metric = 1024; # Between the Thor hotspot's 100 and home Wi-Fi's 2048, so wifi-failover's route wins
    };
    technet.networking.wireguard.networkd = {
        enable = true;
        probe.address = "192.168.0.1";
        reconfigureLinks = [
            "lan0"
            "wireguard0"
        ];
        relay.uplinks = [
            "lan0"
            "wlp2s0"
        ];
    };
    technet.networking.bluetooth.enable = true; # Home Assistant scans BLE for presence and sensors
    technet.networking.wifi = {
        enable = true;
        failover.enable = true;
    };
    technet.media = {
        audio = {
            enable = true;
            systemWide = true;
        };
        codecs.enable = true; # Decodes the webcam stream
    };
    technet.apps.valent.enable = true; # Also the copy Thor displays over waypipe
    technet.apps.shell.atuin.server.enable = true;

    # Heimdall runs the X-Backups server itself, so its agent takes the short way round rather than depending on WireGuard being up
    technet.services.piHole.enable = true;
    technet.services.esphome.enable = true;
    technet.services.mail.enable = true;
    technet.services.matrix.enable = true;
    technet.services.mosquitto = {
        enable = true;
        remoteAccess.enable = true;
        webUi.enable = true;
    };
    technet.services.calibreWeb.enable = true;
    technet.services.comet.enable = true;
    technet.services.freshrss.enable = true;
    technet.services.frigate = {
        enable = true;
        usbReplugId = "1-1";
    };
    technet.services.homeAssistant.enable = true;
    technet.services.jackett = {
        enable = true;
        flareSolverr.enable = true;
    };
    technet.services.lnxlink = {
        enable = true;
        mqtt.passwordSecret = "mosquitto_lnxlink_heimdall_password";
        exclude = [
            "battery"
            "bluetooth"
            "brightness"
            "camera_used"
            "display_env"
            "gamepad"
            "gpu"
            "idle"
            "media"
            "microphone_used"
            "mouse"
            "notify"
            "power_profile"
            "speaker_used"
            "speech_recognition"
            "steam"
            "webcam"
            "wifi"
            "wol"
        ];
    };
    technet.services.qbittorrent.enable = true;
    technet.services.stremio.enable = true;
    technet.services.vlc.enable = true;
    technet.services.xNix.agent = {
        enable = true;
        url = "ws://127.0.0.1:7720/api/agent";
    };
    services.x-nix-agent.switchCommands = {
        preSwitchChecks.boot-space = "test \"$(df --output=pcent /boot | tail -1 | tr -dc 0-9)\" -lt 90";
        healthCommands = {
            nginx = "systemctl is-active --quiet nginx.service";
            atticd = "systemctl is-active --quiet atticd.service";
        };
    };
    technet.services.xMonitor.agent = {
        enable = true;
        url = "ws://127.0.0.1:9611/api/agent/ws"; # Heimdall runs the X-Monitor server itself, so its agent doesn't depend on WireGuard being up
    };
    technet.services.nginx.vhosts.esphome = {
        domain = "esphome.heimdall.technet";
        inherit (config.technet.services.esphome) port;
    };
    technet.services.borgServer.enable = true;
    technet.services.nginx.vhosts.pi-hole = {
        domain = "pi-hole.heimdall.technet";
        port = config.technet.services.piHole.webPort;
    };

    technet.services.xBackups.server.enable = true;
    technet.services.nginx.vhosts.x-backups = {
        domain = "backups.heimdall.technet";
        inherit (config.technet.services.xBackups.server) port;
    };

    technet.services.xBackups.source = {
        enable = true;
        groupReadable = [ "on-disk" ];
    };
    technet.services.xBackups.agent = {
        enable = true;
        url = "ws://127.0.0.1:7710/api/agent";
    };

}
