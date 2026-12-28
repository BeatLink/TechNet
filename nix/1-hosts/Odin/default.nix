# Odin: the laptop

{ config, inputs, ... }:
{
    imports = [
        ./identity.nix
        ./monitors.nix
        inputs.nixos-hardware.nixosModules.lenovo-ideapad-15ach6
    ];

    # Odin's own borg repository: copying it into the other repositories duplicates already-encrypted chunks borg cannot dedupe
    systemd.tmpfiles.settings."Odin-Backups"."/Storage/Backups/.nobackup".f = {
        user = "root";
        group = "root";
        mode = "0644";
    };

    networking = {
        hostName = "Odin";
        hostId = "ee42298c"; # ZFS records pool ownership by host ID; the pools refuse to import if it changes
        networkmanager.ensureProfiles.profiles = {
            "TechNet Wi-Fi".ipv4 = {
                method = "manual";
                addresses = "${config.technet.host.addresses.lan}/24";
                gateway = "192.168.0.1"; # Static addressing runs no DHCP, so without this nothing gives the main table a default route.
            };
            "TechNet WireGuard (Split Tunnel)".ipv4.addresses = "${config.technet.host.addresses.wireguard}/24";
            "TechNet WireGuard (Full Tunnel)".ipv4.addresses = "${config.technet.host.addresses.wireguard}/24";
        };
    };
    system.stateVersion = "24.05"; # Don't change unless reinstalled

    disko.devices.disk.root-drive.device =
        "/dev/disk/by-id/nvme-WDC_PC_SN530_SDBPMPZ-256G-1101_22215C456623";

    programs.ssh.knownHosts.odin = {
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINnDCoaEbXWh0rJshd2alkRQrGo+jsmKssXXMVbivl4p";
        hostNames = [ "localhost" ];
    };

    sops.secrets.agent_github_app_private_key = {
        sopsFile = "${config.technet.security.sops.path}/agent-github-app.yaml";
        key = "github_app_private_key";
    };

    nix = {
        distributedBuilds = false;
        # Three jobs of four threads fill the twelve threads once, rather than twelve jobs each spawning a compiler per thread.
        settings = {
            max-jobs = 3;
            cores = 4;
        };
    };

    technet = {
        platforms = {
            architecture.x86_64.enable = true;
            boot.uefi.enable = true;
            cpu.amd.enable = true;
            gpu.nvidia.enable = true;
            devices.ideapad15ach6.enable = true;
            storage.nvme.enable = true;
        };

        profiles = {
            standard.enable = true;
            workstation.enable = true;
            dev.enable = true;
            gaming.enable = true;
        };

        security = {
            sops.directory = "3-laptop";
            tang.server = {
                enable = true;
                sopsFile = "${config.technet.security.sops.path}/tang.yaml";
            };
        };

        filesystems = {
            root.backend = "zfs";
            data.backend = "zfs";
            # Uncapped the ARC grows to most of RAM, and reclaiming it under a game's sudden allocations stalls the frame loop.
            # A cap below the metadata borg and Syncthing pin evicts all file data and leaves arc_prune spinning, so do not lower arcMax to save RAM.
            zfs = {
                arcMax = 8589934592;
                # Load-bearing: above this ZFS drops cached inodes nobody has open; set higher, they pin the metadata and fragment RAM until the cursor vanishes
                arcDnodeLimit = 536870912;
            };
        };

        system = {
            # Aarch64 builds are emulated here rather than sent to an ARM board: the Rock64 measured 1053s against Odin's 691s for the same package --
            # three A53 cores and 2GB of RAM lose to twelve Zen 3 threads even at a 10-20x emulation penalty.
            nix = {
                aarch64Emulation.enable = true;
                wpeNodeCache.enable = true;
            };
            defaultPowerProfile = "power-saver";
        };

        apps = {
            comms.xChat.enable = true;
            core.codex.localModels.enable = true;
            programming.agentContainers =
                let
                    agentGithubApp = {
                        enable = true;
                        appId = 6434616;
                        privateKeyFile = config.sops.secrets.agent_github_app_private_key.path;
                        defaultOwner = "beatlink";
                        installations = {
                            beatlink = 198584521;
                            x-tech-laboratories = 198585327;
                        };
                    };
                in
                {
                    claude = {
                        enable = true;
                        githubApp = agentGithubApp;
                    };
                    antigravity = {
                        enable = true;
                        githubApp = agentGithubApp;
                    };
                };
            nemo.computer = [ "file:///Storage/Backups Backups" ];
            system.nixtool = {
                enable = true;
                hosts = [
                    "Odin"
                    "Heimdall"
                    "Ragnarok"
                    "Thor"
                ];
                values.TOWBOOT_REPO = "/Storage/Files/13-Tech/Coding/Pinephone/Tow-Boot";
            };
        };

        # Started from their launchers here rather than with the session
        desktop.apps = {
            trilium.autostart = false;
            x-chat.autostart = false;
            x-control.autostart = false;
            x-fitness.autostart = false;
            x-tasks.autostart = false;
        };

        services = {
            authelia.portal.enable = true;
            nginx.vhosts.syncthing.authelia = true;
            xNix.agent = {
                enable = true;
                pull.enable = true; # Deploys from GitHub by itself once Heimdall has been gone half a day
            };
            xMonitor.agent = {
                enable = true;
                desktop.enable = true;
            };
            xBackups = {
                source.enable = true;
                agent = {
                    enable = true;
                    url = "wss://backups.heimdall.technet/api/agent";
                };
            };
        };
    };
}
