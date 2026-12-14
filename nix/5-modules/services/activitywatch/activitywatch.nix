# ActivityWatch ######################################################################################################################################
#
# Records the active window and idle time on monitored hosts into a local aw-server and exports it for the central ActivityWatch server to pull.
# aw-sync pushes pulled buckets back out as well, so monitors only push and the server only pulls, or every host's data multiplies.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.activitywatch;
    hostLower = lib.toLower config.networking.hostName;

    # Load-bearing: nixpkgs ships no aw-sync binary, and aw-sync fails to build under the auditable cargo wrapper
    awServer = pkgs.aw-server-rust.overrideAttrs (old: {
        nativeBuildInputs = lib.filter (input: !(lib.hasPrefix "auditable-cargo" (input.name or ""))) old.nativeBuildInputs;
        cargoBuildFlags = [
            "--package"
            "aw-server"
            "--package"
            "aw-sync"
        ];
    });
    syncDir = "/Storage/Files/14-Productivity/ActivityWatch"; # The Syncthing folder of that name, shared with every mesh peer
    serverPort = 5600;
    pushInterval = "5m";

    # awatcher logs an error every second the screen is locked, and LogFilterPatterns has no effect in the user manager
    awatcher = pkgs.writeShellScript "awatcher" ''
        set -o pipefail
        ${lib.getExe pkgs.awatcher} --port ${toString serverPort} -vv 2>&1 |
            ${pkgs.gnugrep}/bin/grep --line-buffered -v "Current window is unknown"
    '';

    # A monitor on rsync exports into a folder of its own and copies that to Heimdall, since it is not a Syncthing peer
    monitorSyncDir = "%h/.local/share/activitywatch/sync";

    stateDir = "/var/lib/activitywatch";

    # The server refuses cross-origin requests, and the web UI's own requests carry the vhost's origin rather than loopback's
    serverConfig = pkgs.writeTextDir "activitywatch/aw-server-rust/config.toml" ''
        cors = ["https://${cfg.server.domain}"]
    '';

    thorToHeimdall = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIA2KzwzM/NIrIVXNuKr7tl94i3IUfA3uYnDACTBhXcSM activitywatch-thor-to-heimdall";

    # aw-server keeps its device id and config under the XDG directories, which in beatlink's home would not survive a boot
    serverEnv = {
        HOME = stateDir;
        XDG_CONFIG_HOME = "${stateDir}/config";
        XDG_DATA_HOME = "${stateDir}/data";
        XDG_CACHE_HOME = "${stateDir}/cache";
    };

    # Imports exports the Android app nests under a device-name folder, through links so the pull's own empty database stays out of the share
    pullNested = pkgs.writeShellScript "aw-sync-nested" ''
        links="$RUNTIME_DIRECTORY/nested"
        rm -rf "$links"
        mkdir "$links"
        for device in ${syncDir}/*/*/; do
            [ -f "$device/test.db" ] && ln -s "''${device%/}" "$links/$(basename "$device")"
        done
        [ -z "$(ls -A "$links")" ] && exit 0
        exec ${awServer}/bin/aw-sync --port ${toString cfg.server.port} --sync-dir "$links" sync-advanced --mode pull
    '';
in
{
    options.technet.services.activitywatch = {
        monitor = lib.mkEnableOption "recording this host's window and idle activity for ActivityWatch";

        transport = lib.mkOption {
            type = lib.types.enum [
                "syncthing"
                "rsync"
            ];
            default = "syncthing";
            description = "How this monitor's export reaches Heimdall: the shared Syncthing folder, or rsync over SSH for a host outside the mesh.";
        };

        serverAddress = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Address of the host running the ActivityWatch server, which the rsync transport copies this monitor's export to.";
        };

        sessionTarget = lib.mkOption {
            type = lib.types.str;
            default = "graphical-session.target";
            description = "User target at which the session's display is reachable, which the window watcher starts from.";
        };

        server = {
            enable = lib.mkEnableOption "central ActivityWatch server that pulls every monitored host's exports into one web UI";

            domain = lib.mkOption {
                type = lib.types.str;
                default = "activitywatch.${hostLower}.technet";
                description = "HTTPS hostname for nginx.";
            };

            port = lib.mkOption {
                type = lib.types.port;
                default = 5600;
                description = "Loopback HTTP port for the central ActivityWatch server.";
            };
        };
    };

    config = lib.mkMerge [

        # Monitor ####################################################################################################################################
        (lib.mkIf cfg.monitor {
            home-manager.users.beatlink = {
                home.persistence."/Storage/Apps/TechNet/ActivityWatch".directories = [
                    ".local/share/activitywatch"
                ];

                systemd.user.services.aw-server = {
                    Unit.Description = "ActivityWatch server";
                    Service = {
                        ExecStart = "${lib.getExe awServer} --host 127.0.0.1 --port ${toString serverPort}";
                        Restart = "on-failure";
                        RestartSec = 10;
                    };
                    Install.WantedBy = [ "default.target" ];
                };

                systemd.user.services.awatcher = {
                    Unit = {
                        Description = "ActivityWatch window and idle watcher";
                        PartOf = [ "graphical-session.target" ];
                        Requires = [ cfg.sessionTarget ];
                        Wants = [ "aw-server.service" ];
                        After = [
                            cfg.sessionTarget
                            "aw-server.service"
                        ];
                    };
                    Service = {
                        ExecStart = awatcher;
                        Restart = "on-failure";
                        RestartSec = 10;
                    };
                    Install.WantedBy = [ cfg.sessionTarget ];
                };

                systemd.user.services.aw-sync = {
                    Unit = {
                        Description = "Export this host's ActivityWatch history for Heimdall";
                        Requires = [ "aw-server.service" ];
                        After = [ "aw-server.service" ];
                    };
                    Service = {
                        Type = "oneshot";
                        # No mkdir for the Syncthing folder: a directory that exists before Syncthing adds it has no marker, and the folder never starts
                        ExecStart =
                            if cfg.transport == "syncthing" then
                                "${awServer}/bin/aw-sync --port ${toString serverPort} --sync-dir ${syncDir} sync-advanced --mode push"
                            else
                                [
                                    "${pkgs.coreutils}/bin/mkdir -p ${monitorSyncDir}"
                                    "${awServer}/bin/aw-sync --port ${toString serverPort} --sync-dir ${monitorSyncDir} sync-advanced --mode push"
                                    "${pkgs.rsync}/bin/rsync -rt -e ${pkgs.openssh}/bin/ssh ${monitorSyncDir}/ heimdall-activitywatch:"
                                ];
                    };
                };

                systemd.user.timers.aw-sync = {
                    Unit.Description = "Export this host's ActivityWatch history every few minutes";
                    Timer = {
                        OnStartupSec = "5m";
                        OnUnitActiveSec = pushInterval;
                    };
                    Install.WantedBy = [ "timers.target" ];
                };
            };
        })

        # Reaching Heimdall over SSH -----------------------------------------------------------------------------------------------------------------
        (lib.mkIf (cfg.monitor && cfg.transport == "rsync") {
            assertions = [
                {
                    assertion = cfg.serverAddress != null;
                    message = "technet.services.activitywatch.serverAddress must be set for the rsync transport.";
                }
            ];

            sops.secrets.activitywatch_sync_key = {
                sopsFile = "${config.technet.security.sops.path}/activitywatch.yaml";
                owner = "beatlink";
            };

            programs.ssh.extraConfig = ''

                Host heimdall-activitywatch
                    HostName ${cfg.serverAddress}
                    User beatlink
                    IdentityFile ${config.sops.secrets.activitywatch_sync_key.path}
                    IdentitiesOnly yes
            '';
        })

        # Server #####################################################################################################################################
        (lib.mkIf cfg.server.enable {
            # beatlink, because Syncthing writes the shared folder as that user and aw-sync opens the databases in it for writing
            systemd.services.aw-server = {
                description = "ActivityWatch server";
                wantedBy = [ "multi-user.target" ];
                after = [ "network.target" ];
                unitConfig.RequiresMountsFor = [ stateDir ];
                environment = serverEnv // {
                    XDG_CONFIG_HOME = "${serverConfig}";
                };
                serviceConfig = {
                    User = "beatlink";
                    Group = "beatlink";
                    ExecStart = "${lib.getExe awServer} --host 127.0.0.1 --port ${toString cfg.server.port} --dbpath ${stateDir}/sqlite.db";
                    Restart = "on-failure";
                    RestartSec = 10;
                };
            };

            environment.persistence."/Storage/Services/ActivityWatch".directories = [
                {
                    directory = stateDir;
                    user = "beatlink";
                    group = "beatlink";
                    mode = "0700";
                }
            ];

            systemd.services.aw-sync = {
                description = "Import every monitored host's ActivityWatch export";
                requires = [ "aw-server.service" ];
                after = [ "aw-server.service" ];
                unitConfig.RequiresMountsFor = [
                    stateDir
                    syncDir
                ];
                environment = serverEnv;
                serviceConfig = {
                    Type = "oneshot";
                    User = "beatlink";
                    Group = "beatlink";
                    RuntimeDirectory = "aw-sync";
                    # aw-server counts as started before it listens, so a run the timer fires while it restarts fails and rolls back a switch
                    ExecStartPre = lib.getExe (
                        pkgs.writeShellApplication {
                            name = "aw-server-wait";
                            runtimeInputs = [ pkgs.curl ];
                            text = ''
                                for _ in $(seq 60); do
                                    if curl --silent --fail --output /dev/null http://127.0.0.1:${toString cfg.server.port}/api/0/info; then
                                        exit 0
                                    fi
                                    sleep 1
                                done
                                echo "aw-server still not answering after 60s" >&2
                                exit 1
                            '';
                        }
                    );
                    ExecStart = [
                        "${awServer}/bin/aw-sync --port ${toString cfg.server.port} --sync-dir ${syncDir} sync-advanced --mode pull"
                        pullNested
                    ];
                };
            };

            systemd.timers.aw-sync = {
                wantedBy = [ "timers.target" ];
                timerConfig = {
                    OnBootSec = "5m";
                    OnUnitActiveSec = "5m";
                };
            };

            # Thor is outside the Syncthing mesh, so its key may write files under the shared folder and do nothing else on this host
            users.users.beatlink.openssh.authorizedKeys.keys = [
                ''restrict,command="${pkgs.rrsync}/bin/rrsync -wo ${syncDir}" ${thorToHeimdall}''
            ];
            # Thor's upload would otherwise start and stop beatlink's user manager every 5 minutes, failing any switch that reloads it then
            users.users.beatlink.linger = true;

            technet.services.nginx.vhosts.activitywatch = lib.mkIf config.technet.services.nginx.enable {
                inherit (cfg.server) domain port;
            };

            # The server refuses any Host header but its own loopback name, so the proxy has to send that one
            services.nginx.virtualHosts.activitywatch.locations."/" =
                lib.mkIf config.technet.services.nginx.enable
                    {
                        recommendedProxySettings = lib.mkForce false;
                        extraConfig = "proxy_set_header Host localhost;";
                    };
        })
    ];
}
