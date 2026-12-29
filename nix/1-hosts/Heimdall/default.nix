# Heimdall: the home server

{ config, inputs, ... }:
{
    imports = [
        ./identity.nix
        ./hardware.nix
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

    # Above the default 50% and 60%: every host's system builds here, and at 50% of the 31GB systemd-oomd killed nix-daemon 22 times on 2026-12-25 and 26.
    systemd.slices.nix-work.sliceConfig = {
        MemoryHigh = "65%";
        MemoryMax = "75%";
    };

    # gixy's advice fails the build. A module that sets its own skips replaces nixpkgs' defaults, so the ones needed here are named again.
    # Set here and not in nginx.nix: hosts pinned to an older nixpkgs have no such option, and every host's evaluation reads theirs.
    services.nginx.checkConfig.skips = [
        "try_files_is_evil_too" # Asks for open_file_cache, which only saves stat calls
        "proxy_buffering_off" # Streams and large uploads are passed through unbuffered on purpose
        "add_header_redefinition" # nixpkgs' Frigate vhost sets headers per location, which drops the inherited HSTS header there
    ];

    technet = {
        platforms = {
            devices.thinkcentreM710q.enable = true;
            network.realtekEthernet.enable = true;
            storage.sdCard.enable = true;
        };

        profiles = {
            standard.enable = true;
            server.enable = true;
            desktop.enable = true;
        };

        security.sops.directory = "2-server";

        filesystems = {
            root.backend = "zfs";
            data.backend = "zfs";
            zfs.shingledDisks.enable = true;
        };

        system = {
            nix = {
                aarch64Emulation.enable = true; # The nightly builds compile Thor's closure here, since the phone does not build its own
                wpeNodeCache.enable = true;
                glassCache.enable = true; # Freya's armv7l packages
                xDeCache.enable = true;
            };
            serialConsole.enable = true;
            journal.frequentSync.enable = true;
            watchdog = {
                enable = true;
                panic = true;
            };
            lockupPanic = {
                enable = true;
                # Not panic: ZFS txg_sync stalls past 120 s here and recovers on its own
                hungTask = "log";
            };
            memoryTrail.enable = true;
        };

        networking = {
            ethernet = {
                address = "${config.technet.host.addresses.lan}/24";
                gateway = "192.168.0.1";
                metric = 1024; # Between the Thor hotspot's 100 and home Wi-Fi's 2048, so wifi-failover's route wins
            };
            wireguard.networkd = {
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
            shell.atuin = {
                server.enable = true;
                web.enable = true;
            };
        };

        services = {
            nginx.enable = true;
            syncthing = {
                enable = true;
                xMonitorApiKey.enable = true;
                defaultType = "receiveonly"; # Held until the area move settles on every peer
                umask = "0002"; # Keeps files pulled into eBooks writable by the ebooks group (calibre-web-nextgen.nix); applies to all folders
            };

            attic = {
                enable = true;
                zfsDataset = "data-pool-Heimdall/storage/attic";
                pinephoneKernelMirror.enable = true;
                packetTracerMirror.enable = true;
            };
            authelia = {
                enable = true;
                portalHosts = [ "odin" ];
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
            homeAssistant = {
                enable = true;
                soundPlayer.enable = true;
            };
            homepage.enable = true;
            jackett = {
                enable = true;
                flareSolverr.enable = true;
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
            waypipe.server.enable = true;

            # Heimdall runs the X-Backups, X-Monitor, and X-Nix servers itself, so its agents take loopback rather than depending on WireGuard
            xBackups = {
                server.enable = true;
                source = {
                    enable = true;
                    groupReadable = [ "on-disk" ];
                };
                agent.url = "ws://127.0.0.1:7710/api/agent";
            };
            xBooks.enable = true;
            xPad.enable = true;
            xBudget.enable = true;
            xControl.enable = true;
            xFitness.enable = true;
            xGames.enable = true;
            xMonitor = {
                server.enable = true;
                agent.url = "ws://127.0.0.1:9611/api/agent/ws";
            };
            xMovies.enable = true;
            xMusic.enable = true;
            xNix = {
                server.enable = true;
                agent = {
                    url = "ws://127.0.0.1:7720/api/agent";
                    checkBootSpace.enable = true;
                };
            };
            xStream.enable = true;
            xTasks.enable = true;
        };
    };
}
