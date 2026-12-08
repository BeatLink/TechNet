# Heimdall: the home server

{ config, inputs, ... }:
{
    imports = [
        ./identity.nix
        ./hardware.nix
        ./syncthing.nix
        ./storage-dependents.nix
        inputs.arion.nixosModules.arion
    ];

    networking = {
        hostName = "Heimdall";
        hostId = "e5aa3553"; # ZFS records pool ownership by host ID; the pools refuse to import if it changes
    };
    system.stateVersion = "24.11"; # Don't change unless reinstalled

    disko.devices.disk.root-drive.device =
        "/dev/disk/by-id/nvme-SAMSUNG_MZALQ256HAJD-000L2_S4ULNF0NB92732";

    nix = {
        # X-Monitor's builds run inside nix-daemon, so the daemon's own scheduling is what keeps an hours-long emulated build off the services.
        daemonCPUSchedPolicy = "idle";
        daemonIOSchedClass = "idle";

        # Two jobs of two threads, at most four compilers on the four cores. Since X-Nix builds every host here, the default of four jobs each using
        # every core ran sixteen rustc and cc1plus at up to 1GB apiece; on 2026-11-28 that pushed 10GB into swap and stalled the services.
        # The nightly builds of every host share the root pool with / and once filled it, so the store is collected before them (X-Nix's gc.collect_at)
        # and during them.
        settings = {
            max-jobs = 2;
            cores = 2;
            min-free = 5 * 1024 * 1024 * 1024;
            max-free = 15 * 1024 * 1024 * 1024;
        };
    };

    services.x-nix-agent.switchCommands = {
        preSwitchChecks.boot-space = "test \"$(df --output=pcent /boot | tail -1 | tr -dc 0-9)\" -lt 90";
        healthCommands = {
            nginx = "systemctl is-active --quiet nginx.service";
            atticd = "systemctl is-active --quiet atticd.service";
        };
    };

    technet = {
        platforms = {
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

        profiles = {
            standard.enable = true;
            desktop.enable = true;
        };

        security = {
            sops.directory = "2-server";
            clevis.enable = true;
        };

        filesystems = {
            root.backend = "zfs";
            data.backend = "zfs";
            zfs.shingledDisks.enable = true;
        };

        system = {
            nix = {
                aarch64Emulation.enable = true; # The nightly builds compile Thor's closure here, since the phone does not build its own
                wpeNodeCache.enable = true;
                xDeCache.enable = true;
            };
            serialConsole.enable = true;
        };

        networking = {
            ethernet = {
                enable = true;
                address = "${config.technet.host.addresses.lan}/24";
                gateway = "192.168.0.1";
                metric = 1024; # Between the Thor hotspot's 100 and home Wi-Fi's 2048, so wifi-failover's route wins
            };
            wireguard.networkd = {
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
            bluetooth.enable = true; # Home Assistant scans BLE for presence and sensors
            wifi = {
                enable = true;
                failover.enable = true;
            };
        };

        media = {
            audio = {
                enable = true;
                systemWide = true;
            };
            codecs.enable = true; # Decodes the webcam stream
        };

        apps = {
            phoneApps.enable = true;
            valent.enable = true; # Also the copy Thor displays over waypipe
            shell.atuin = {
                server.enable = true;
                web.enable = true;
            };
        };

        services = {
            nginx = {
                enable = true;
                vhosts = {
                    esphome = {
                        domain = "esphome.heimdall.technet";
                        inherit (config.technet.services.esphome) port;
                    };
                    pi-hole = {
                        domain = "pi-hole.heimdall.technet";
                        port = config.technet.services.piHole.webPort;
                    };
                    x-backups = {
                        domain = "backups.heimdall.technet";
                        inherit (config.technet.services.xBackups.server) port;
                    };
                };
            };

            activitywatch.server.enable = true;
            attic = {
                enable = true;
                zfsDataset = "data-pool-Heimdall/storage/attic";
                pinephoneKernelMirror.enable = true;
            };
            blockurl = {
                enable = true;
                zfsDataset = "data-pool-Heimdall/storage/blockurl";
            };
            borgServer.enable = true;
            calibreWeb.enable = true;
            comet.enable = true;
            esphome.enable = true;
            freshrss.enable = true;
            frigate = {
                enable = true;
                usbReplugId = "1-1";
            };
            homeAssistant.enable = true;
            homepage.enable = true;
            jackett = {
                enable = true;
                flareSolverr.enable = true;
            };
            lnxlink = {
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
            mail.enable = true;
            matrix.enable = true;
            mosquitto = {
                enable = true;
                remoteAccess.enable = true;
                webUi.enable = true;
            };
            piHole.enable = true;
            postgresql = {
                enable = true;
                zfsDataset = "data-pool-Heimdall/storage/postgresql";
            };
            qbittorrent.enable = true;
            radicale.enable = true;
            stremio.enable = true;
            traccar.enable = true;
            trilium.enable = true;
            unbound.enable = true;
            vlc.enable = true;
            waypipe.server.enable = true;

            # Heimdall runs the X-Backups, X-Monitor, and X-Nix servers itself, so its agents take loopback rather than depending on WireGuard
            xBackups = {
                server.enable = true;
                source = {
                    enable = true;
                    groupReadable = [ "on-disk" ];
                };
                agent = {
                    enable = true;
                    url = "ws://127.0.0.1:7710/api/agent";
                };
            };
            xBudget.enable = true;
            xFitness.enable = true;
            xMediaTracker.enable = true;
            xMonitor = {
                server.enable = true;
                agent = {
                    enable = true;
                    url = "ws://127.0.0.1:9611/api/agent/ws";
                };
            };
            xMusic.enable = true;
            xNix = {
                server.enable = true;
                agent = {
                    enable = true;
                    url = "ws://127.0.0.1:7720/api/agent";
                };
            };
            xStream.enable = true;
            xTasks.enable = true;
        };
    };
}
