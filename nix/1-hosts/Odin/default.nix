# Odin: the laptop

{ config, inputs, ... }:
{
    imports = [
        ./identity.nix
        ./monitors.nix
        inputs.nixos-hardware.nixosModules.lenovo-ideapad-15ach6
    ];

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

    programs = {
        fuse.userAllowOther = true;
        ssh.knownHosts.odin = {
            publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINnDCoaEbXWh0rJshd2alkRQrGo+jsmKssXXMVbivl4p";
            hostNames = [ "localhost" ];
        };
    };

    nix = {
        distributedBuilds = false;
        # Three jobs of four threads fill the twelve threads once, rather than twelve jobs each spawning a compiler per thread.
        settings = {
            max-jobs = 3;
            cores = 4;
        };
    };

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

    home-manager.sharedModules = [
        inputs.xdg-autostart.homeManagerModules.xdg-autostart
    ];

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
            desktop.enable = true;
        };

        security = {
            sops = {
                directory = "3-laptop";
                secretServiceKey.enable = true;
            };
            tang.server = {
                enable = true;
                sopsFile = "${config.technet.security.sops.path}/tang.yaml";
            };
        };

        filesystems = {
            root.backend = "zfs";
            data.backend = "zfs";
            # Uncapped the ARC grows to most of RAM, and reclaiming it under a game's sudden allocations stalls the frame loop.
            # Raising dnode limit to half the cap avoids arc_prune spinning on metadata eviction without growing the ARC cap.
            zfs = {
                arcMax = 2147483648;
                arcDnodeLimit = 1073741824;
            };
            storage.extraPlaces = [
                "Backups"
                "ISOs"
                "Projects"
                "VMs"
            ];
        };

        system = {
            # Aarch64 builds are emulated here rather than sent to an ARM board: the Rock64 measured 1053s against Odin's 691s for the same package --
            # three A53 cores and 2GB of RAM lose to twelve Zen 3 threads even at a 10-20x emulation penalty.
            nix = {
                aarch64Emulation.enable = true;
                wpeNodeCache.enable = true;
            };
            memoryGuard.enable = true;
            defaultPowerProfile = "power-saver";
        };

        desktop = {
            appSlices.enable = true;
            cinnamon.enable = true;
            dconf.roots = [ ./valent-dconf ];
        };

        theme.enable = true;
        mcp.enable = true;

        networking = {
            networkManager.enable = true;
            wireguard.networkManager.enable = true;
            bluetooth = {
                enable = true;
                pairing.enable = true;
            };
        };

        media = {
            audio = {
                enable = true;
                clientTools.enable = true;
            };
            codecs.enable = true;
        };

        apps = {
            firefox.enable = true;
            valent.enable = true;
            comms = {
                discord.enable = true;
                element.enable = true;
                thunderbird.enable = true;
                whatsapp.enable = true;
            };
            core = {
                codex = {
                    enable = true;
                    localModels.enable = true;
                };
                keepassxc.enable = true;
                trilium.enable = true;
                xBudget.enable = true;
                xFitness.enable = true;
                xMediaTracker.enable = true;
                xStream.enable = true;
                xTasks.enable = true;
            };
            fun = {
                calibreWeb.enable = true;
                ckan.enable = true;
                freetube.enable = true;
                gmusicbrowser.enable = true;
                heroic.enable = true;
                itch.enable = true;
                lmms.enable = true;
                newsflash.enable = true;
                nitrox.enable = true;
                picard.enable = true;
                playitslowly.enable = true;
                quodlibet.enable = true;
                steam.enable = true;
                stremio.enable = true;
                vlc.enable = true;
                xMusic.enable = true;
            };
            programming = {
                antigravity.enable = true;
                battletimeAppbuilder.enable = true;
                claudeChatManager.enable = true;
                claudeDesktop.enable = true;
                gh.enable = true;
                nodejs.enable = true;
                sqlitebrowser.enable = true;
                vscodium = {
                    enable = true;
                    workstation.enable = true;
                };
            };
            system = {
                baobab.enable = true;
                blueman.enable = true;
                context.enable = true;
                dconfEditor.enable = true;
                missionCenter.enable = true;
                nemo = {
                    enable = true;
                    trilium.enable = true;
                };
                tilix.enable = true;
                variety.enable = true;
                nixtool = {
                    enable = true;
                    hosts = [
                        "Odin"
                        "Heimdall"
                        "Ragnarok"
                        "Thor"
                    ];
                    values.TOWBOOT_REPO = "/Storage/Files/Projects/Coding/Pinephone/Tow-Boot";
                };
            };
            technet = {
                activitywatch.enable = true;
                battletimeCompanion.enable = true;
                rebindClevis.enable = true;
                rotatePassphrase.enable = true;
                syncthingDesktop.enable = true;
            };
            tools = {
                adb.enable = true;
                calculator.enable = true;
                cheese.enable = true;
                czkawka.enable = true;
                drawio.enable = true;
                fileroller.enable = true;
                galleryDl.enable = true;
                gitSigning.enable = true;
                inkscape.enable = true;
                libreoffice.enable = true;
                linuxSidebar.enable = true;
                packetTracer.enable = true;
                pix.enable = true;
                separator.enable = true;
                universalAndroidDebloater.enable = true;
                videoDownloader.enable = true;
                virtManager.enable = true;
                wmctrl.enable = true;
                xed.enable = true;
                xviewer.enable = true;
            };
        };

        services = {
            activitywatch = {
                monitor = true;
                sessionTarget = "display.target"; # Cinnamon hands the user manager its display only after graphical-session.target
            };
            nginx.localNames = true;
            xNix.agent.enable = true;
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
            lnxlink = {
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
        };
    };
}
