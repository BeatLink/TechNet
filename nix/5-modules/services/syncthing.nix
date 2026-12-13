# Syncthing Mesh
#
# SyncThing is the main file synchronization system across all devices in the TechNet. By keeping files on multiple redundant devices it
# also acts as a first line backup mechanism.
#
# The folder set and the tuning that has to agree on every peer live here rather than in each host's own syncthing module, because they
# are one shared contract: a folder id, a sync type or a set of ignore patterns that differs between two peers does not fail at build
# time, it fails at runtime as a folder that will not settle. Peers and their folders come from each host's identity (syncthing.id,
# syncthing.folders), so the peer list and every folder's device list are derived. `enable` runs Syncthing as beatlink's system service
# with its keys from sops and this mesh's settings; a Home Manager host reads `technet.services.syncthing.settings` into its user unit.
#
# ThorX is the Android phone, at thorx.technet / 10.100.100.5. Its Syncthing is configured on the device rather than through Nix, so it
# has only an identity (nix/1-hosts/ThorX/identity.nix) and no system.
#
# ThorX rejoined under a new device ID with a fresh index over stale files, so it can resurrect what the mesh already deleted; versioning
# on each host is the recovery path, and ThorX's own folder type -- set in the Android app -- is the only place a "hosts win" bias lives.
#
# Thor, the PinePhone at thor.technet / 10.100.100.4, is not a peer. It ran Syncthing until it was deprovisioned; the config was removed
# rather than left disabled, so nothing here should grow a Thor entry back without the host module coming with it.
#
{
    config,
    lib,
    pkgs,
    technetHosts,
    ...
}:

let
    cfg = config.technet.services.syncthing;

    areas = import ../../6-lib/areas.nix;

    peers = lib.filterAttrs (_: host: host.syncthing.id != null) technetHosts;

    # Every host whose identity sets a syncthing.id is a peer, reached by its .technet name, which Pi-hole answers with the LAN address at home
    devices = lib.mapAttrs (name: host: {
        id = host.syncthing.id;
        addresses = [ "tcp://${lib.toLower name}.technet:22000" ];
    }) peers;

    allPeers = lib.attrNames devices;

    # The peers sharing a folder are the ones whose identity lists it in syncthing.folders.
    members =
        folder:
        lib.attrNames (lib.filterAttrs (_: host: builtins.elem folder host.syncthing.folders) peers);

    # Merged into every folder's patterns; (?d) lets peers delete what they already hold
    commonIgnorePatterns = [
        "(?d)node_modules"
        "(?d)/**/target/debug"
        "(?d)/**/target/release"
        "(?d)__pycache__"
        "(?d).venv"
        "(?d)*.pyc"
    ];

    folders = lib.genAttrs areas (_: { }) // {
        "0-Inbox".ignorePatterns = [ "(?d)*.parts" ];
        "15-Fun".ignorePatterns = [
            ".thumbnails"
            ".database_uuid"
            ".nomedia"
        ];
        # aw-sync's exports, one database per monitored host; Thor's arrives on Heimdall by rsync and travels on from there.
        ActivityWatch = {
            ignorePatterns = [
                "(?d)*.db-journal"
                "(?d)*.db-wal"
                "(?d)*.db-shm"
            ];
        };
        eBooks = {
            # Heimdall's tree is shared by several service accounts through the ebooks group, and chmod is owner-only, so it must not apply peers' mode bits.
            ignorePerms.Heimdall = true;
        };
        Projects = {
            # Holds live git repositories, so batch their constant .git rewrites instead of announcing each one.
            fsWatcherDelayS = 60;
            ignorePatterns = [
                "(?d)/**/.claude/worktrees"
            ];
        };
        Sounds = { };
        # Heimdall seeds and Ragnarok keeps a versioned copy; Odin's copy carries a .nobackup marker, so no borg backup takes it. The phone has no use for the tree.
        Torrents = {
            ignorePatterns = [
                "(?d)*.!qB"
                "(?d)/Downloading"
            ];
        };
        # Frigate on Heimdall owns the tree and prunes it on its own retention schedule; the recordings sit one level down so its
        # pruning of empty directories never reaches the folder marker.
        Frigate = {
            # No trashcan: a peer mirroring a rolling window would keep every pruned recording for another 30 days.
            versioning = null;
        };
    };
    folderIds = {
        "0-Inbox" = "w17b8-hj52r";
        "1-Career" = "3ecv3-p1nit";
        "2-Finances" = "sbmv9-2j7gi";
        "3-Legal" = "87c9u-lbc6f";
        "4-Home" = "j0per-vfwqa";
        "5-Car" = "fylks-zvbw2";
        "6-Fitness" = "030mj-3m5r2";
        "7-Grooming" = "d3yrj-szo91";
        "8-Sexual" = "1kpjo-qizcz";
        "9-Social" = "s29f9-qp5q1";
        "10-Health" = "e5kbk-dp7wu";
        "11-Mental" = "wlqss-0uh05";
        "12-Identity" = "0li0j-0de50";
        "13-Tech" = "dxs17-los1v";
        "14-Productivity" = "dten9-3g4gm";
        "15-Fun" = "zq0td-y8gd8";
        ActivityWatch = "p5bxq-3be7k";
        eBooks = "kj0id-3vcea";
        Projects = "xjtvv-cyqwv";
        Frigate = "1zpxr-recdg";
        Sounds = "kae2q-5740v";
        Torrents = "rsvib-eb6yb";
    };
    # A folder whose path, sync type or permission handling differs per peer keys them by device name; everything else takes the shared default.
    perHost =
        folder: attr: default:
        let
            entries = folder.${attr} or { };
        in
        entries.${cfg.self} or entries.default or default;

    # Load-bearing: without it a host configures folders it is not a member of and scans them for nothing.
    hostFolders = lib.filterAttrs (name: _: builtins.elem cfg.self (members name)) folders;

    # Folders that live inside an area folder, which must ignore them or both would carry the same files.
    nested = {
        ActivityWatch = "14-Productivity";
        eBooks = "15-Fun";
        Frigate = "4-Home";
        Sounds = "15-Fun";
        Torrents = "0-Inbox";
    };

    nestedIgnores =
        area: map (child: "/${child}") (lib.attrNames (lib.filterAttrs (_: parent: parent == area) nested));

    folderPath =
        name: folder:
        perHost folder "paths" (
            if nested ? ${name} then "/Storage/Files/${nested.${name}}/${name}" else "/Storage/Files/${name}"
        );
in
{
    options.technet.services.syncthing = {
        enable = lib.mkEnableOption "Syncthing as a system service in the mesh, with its keys from sops";

        self = lib.mkOption {
            type = lib.types.enum allPeers;
            default = config.networking.hostName;
            defaultText = lib.literalExpression "config.networking.hostName";
            description = "This host's device name within the mesh.";
        };

        apiKeyOnChange = lib.mkOption {
            type = lib.types.lines;
            default = "";
            description = "Shell run once the API key from sops has replaced the one Syncthing generated.";
        };

        defaultType = lib.mkOption {
            type = lib.types.enum [
                "sendreceive"
                "sendonly"
                "receiveonly"
            ];
            default = "sendreceive";
            description = ''
                Folder type this host takes where the folder does not name one
                itself. A receiveonly host still accepts everything the mesh
                sends but never propagates its own changes, so deleting a file
                locally cannot remove it from the other peers.
            '';
        };

        folderOptions = lib.mkOption {
            type = lib.types.attrs;
            default = { };
            description = ''
                Per-folder settings merged under every folder on this host, for
                tuning that is host-local rather than part of the shared
                contract (scan intervals, worker pool sizes).
            '';
        };

        backupTier.enable = lib.mkEnableOption "receive-only staggered versioning, single-threaded btrfs scanning, and /persistent SQLite index";

        xMonitorApiKey.enable = lib.mkEnableOption "extracting Syncthing's API key for X-Monitor and restarting X-Monitor on rotation";

        umask = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Optional UMask for the Syncthing system service.";
        };

        nginx = {
            enable = lib.mkOption {
                type = lib.types.bool;
                default = true;
                description = "Expose Syncthing's web UI through nginx.";
            };

            localOnly = lib.mkEnableOption "proxy only on localNames (forceSSL without proxyHeaders)";
        };

        settings = lib.mkOption {
            type = lib.types.attrs;
            readOnly = true;
            description = "Syncthing settings for this host, to read into services.syncthing.settings.";
        };

        applyApiKeyScript = lib.mkOption {
            type = lib.types.raw;
            readOnly = true;
            description = "Function from { config_file, key_file, on_change } to a script that sets Syncthing's API key to the one in key_file.";
        };

        environment = lib.mkOption {
            type = lib.types.attrsOf lib.types.str;
            readOnly = true;
            description = "Environment for every peer's Syncthing process; system services get it here, Home Manager hosts read it into their user unit.";
        };

        serviceConfig = lib.mkOption {
            type = lib.types.attrs;
            readOnly = true;
            description = "Scheduling for every peer's Syncthing; system services get it here, Home Manager hosts read it into their user unit.";
        };
    };

    config.assertions = lib.mapAttrsToList (
        name: host:
        let
            unknown = lib.subtractLists (lib.attrNames folders) host.syncthing.folders;
        in
        {
            assertion = unknown == [ ];
            message = "${name}'s syncthing.folders names folders the mesh does not define: ${lib.concatStringsSep ", " unknown}";
        }
    ) peers;

    config.technet.services.syncthing.environment = {
        STDBDELETERETENTIONINTERVAL = "2160h"; # A peer offline longer than this can bring back files the mesh deleted
    };

    # Weights rather than ceilings, so Syncthing runs at full speed on an idle host and yields only while something else wants the CPU or disk.
    # SCHED_IDLE is avoided: a TLS handshake it cannot schedule inside the peer's timeout drops as EOF and the mesh loses the connection.
    config.technet.services.syncthing.serviceConfig = {
        Nice = 19;
        CPUSchedulingPolicy = "batch";
        IOSchedulingClass = "best-effort";
        IOSchedulingPriority = 7;
    };

    # A top-level slice, because weights only compete among siblings: inside system.slice it could not yield to borg sessions in user.slice.
    config.systemd.slices = lib.mkIf config.services.syncthing.enable {
        sync.sliceConfig = {
            CPUWeight = 20;
            IOWeight = 20;
        };
    };

    config.technet.services.syncthing.defaultType = lib.mkIf (cfg.enable && cfg.backupTier.enable) (
        lib.mkDefault "receiveonly"
    );
    config.technet.services.syncthing.apiKeyOnChange =
        lib.mkIf (cfg.enable && cfg.xMonitorApiKey.enable)
            (
                lib.mkDefault "systemctl start syncthing-x-monitor-api-key.service && systemctl try-restart --no-block x-monitor.service"
            );
    config.technet.services.syncthing.folderOptions = lib.mkIf cfg.enable (
        lib.mkDefault (
            {
                rescanIntervalS = 86400;
                fsWatcherEnabled = true;
                fsWatcherDelayS = 60;
            }
            // lib.optionalAttrs cfg.backupTier.enable {
                versioning = {
                    type = "staggered";
                    params = {
                        cleanInterval = "3600";
                        maxAge = "0";
                    };
                };
                hashers = 1;
                copiers = 1;
                copyRangeMethod = "copy_file_range";
                caseSensitiveFS = true;
            }
        )
    );

    config.technet.filesystems.storage.dependents = lib.mkIf cfg.enable [
        "syncthing"
        "syncthing-init"
    ];

    config.technet.services.nginx.vhosts.syncthing =
        lib.mkIf
            (
                cfg.enable
                && cfg.nginx.enable
                && (config.technet.services.nginx.enable || config.technet.services.nginx.localNames)
            )
            (
                if cfg.nginx.localOnly then
                    {
                        port = 8384;
                        forceSSL = true;
                        proxyHeaders = false;
                    }
                else
                    {
                        domain = "syncthing.${lib.toLower config.networking.hostName}.technet";
                        port = 8384;
                    }
            );

    config.sops.secrets = lib.mkIf cfg.enable {
        syncthing_cert = {
            sopsFile = "${config.technet.security.sops.path}/syncthing.yaml";
            owner = "beatlink";
        };
        syncthing_key = {
            sopsFile = "${config.technet.security.sops.path}/syncthing.yaml";
            owner = "beatlink";
        };
        syncthing_gui_password = {
            sopsFile = "${config.technet.security.sops.commonPath}/syncthing.yaml";
            owner = "beatlink";
        };
        syncthing_api_key = {
            sopsFile = "${config.technet.security.sops.path}/syncthing.yaml";
            restartUnits = [
                "syncthing-api-key.service"
            ]
            ++ lib.optional config.technet.services.homepage.enable "homepage-dashboard.service";
        };
    };

    config.services.syncthing = lib.mkIf cfg.enable {
        enable = true;
        openDefaultPorts = true;
        user = "beatlink";
        group = "beatlink";
        databaseDir = lib.mkDefault (
            if cfg.backupTier.enable then
                "/var/lib/syncthing-database"
            else
                "/Storage/Services/Syncthing/Database"
        );
        dataDir = lib.mkDefault "/Storage/Services/Syncthing/Data";
        configDir = lib.mkDefault "/Storage/Services/Syncthing/Config";
        cert = config.sops.secrets.syncthing_cert.path;
        key = config.sops.secrets.syncthing_key.path;
        guiPasswordFile = config.sops.secrets.syncthing_gui_password.path;
        overrideDevices = true;
        overrideFolders = true;
        settings = lib.recursiveUpdate cfg.settings {
            options = {
                maxConcurrentIncomingRequestKiB = 32768;
                progressUpdateIntervalS = 30;
            };
            gui = {
                user = "beatlink";
            }
            // lib.optionalAttrs (!cfg.nginx.localOnly) {
                insecureSkipHostcheck = true;
            };
        };
    };

    config.environment.persistence."/persistent".directories =
        lib.mkIf (cfg.enable && cfg.backupTier.enable)
            [
                {
                    directory = "/var/lib/syncthing-database";
                    user = "beatlink";
                    group = "beatlink";
                    mode = "0700";
                }
            ];

    config.systemd.tmpfiles.settings."Syncthing" = lib.mkIf (cfg.enable && cfg.backupTier.enable) {
        "/Storage/Services".d = {
            user = "beatlink";
            group = "beatlink";
            mode = "0755";
        };
        "/Storage/Services/Syncthing".d = {
            user = "beatlink";
            group = "beatlink";
            mode = "0755";
        };
    };

    config.systemd.timers = lib.mkIf (cfg.enable && cfg.xMonitorApiKey.enable) {
        syncthing-x-monitor-api-key = {
            wantedBy = [ "timers.target" ];
            timerConfig = {
                OnBootSec = "1m";
                OnUnitActiveSec = "1h";
            };
        };
    };

    config.systemd.services = lib.mkMerge [
        (lib.mkIf config.services.syncthing.enable {
            syncthing = {
                environment = cfg.environment;
                serviceConfig =
                    cfg.serviceConfig
                    // {
                        Slice = "sync.slice";
                    }
                    // lib.optionalAttrs (cfg.umask != null) {
                        UMask = cfg.umask;
                    };
            };
        })

        (lib.mkIf cfg.enable {
            syncthing-api-key = {
                description = "Apply Syncthing's API key from sops";
                after = [ "syncthing-init.service" ];
                wants = [ "syncthing-init.service" ];
                wantedBy = [ "multi-user.target" ];
                serviceConfig = {
                    Type = "oneshot";
                    RuntimeDirectory = "syncthing-api-key";
                    RuntimeDirectoryMode = "0700";
                };
                script = cfg.applyApiKeyScript {
                    config_file = "${config.services.syncthing.configDir}/config.xml";
                    key_file = config.sops.secrets.syncthing_api_key.path;
                    on_change = cfg.apiKeyOnChange;
                };
            };
        })

        (lib.mkIf (cfg.enable && cfg.xMonitorApiKey.enable) {
            syncthing-x-monitor-api-key = {
                description = "Extract Syncthing's API key for X-Monitor";
                after = [ "syncthing-init.service" ];
                serviceConfig.Type = "oneshot";
                script = ''
                    ${pkgs.libxml2}/bin/xmllint --xpath 'string(configuration/gui/apikey)' \
                        ${config.services.syncthing.configDir}/config.xml \
                        > /Storage/Services/Syncthing/.x-monitor-api-key.new
                    chown root:x-monitor-credentials /Storage/Services/Syncthing/.x-monitor-api-key.new
                    chmod 0440 /Storage/Services/Syncthing/.x-monitor-api-key.new
                    mv -f /Storage/Services/Syncthing/.x-monitor-api-key.new \
                        /Storage/Services/Syncthing/x-monitor-api-key
                '';
            };
        })
    ];

    # Syncthing generates its own API key, so this swaps in the one from sops through the REST API whenever the two differ.
    # Keys travel through files in $RUNTIME_DIRECTORY, never argv, so no process listing can show them.
    config.technet.services.syncthing.applyApiKeyScript =
        {
            config_file,
            key_file,
            on_change ? "",
        }:
        ''
            set -euo pipefail
            read_key() { ${pkgs.libxml2}/bin/xmllint --xpath 'string(configuration/gui/apikey)' "${config_file}"; }
            current_key=$(read_key)
            if [ "$current_key" = "$(cat "${key_file}")" ]; then
                exit 0
            fi
            ${pkgs.curl}/bin/curl -sSf --retry 60 --retry-delay 2 --retry-all-errors -o /dev/null http://127.0.0.1:8384/rest/noauth/health
            printf 'X-API-Key: %s\n' "$current_key" > "$RUNTIME_DIRECTORY/headers"
            ${pkgs.jq}/bin/jq -n --rawfile key "${key_file}" '{apiKey: ($key | rtrimstr("\n"))}' > "$RUNTIME_DIRECTORY/body"
            # Syncthing restarts its GUI listener on this change and can drop the reply, so success is judged from config.xml instead.
            ${pkgs.curl}/bin/curl -sS -o /dev/null \
                -H @"$RUNTIME_DIRECTORY/headers" -H 'Content-Type: application/json' \
                -X PATCH --data @"$RUNTIME_DIRECTORY/body" http://127.0.0.1:8384/rest/config/gui || true
            for _ in $(seq 30); do
                if [ "$(read_key)" = "$(cat "${key_file}")" ]; then
                    ${on_change}
                    exit 0
                fi
                sleep 1
            done
            echo "Syncthing did not take the new API key" >&2
            exit 1
        '';

    config.technet.services.syncthing.settings = {
        options = {
            globalAnnounceEnabled = false;
            relaysEnabled = false;
            natEnabled = false;
            urAccepted = -1;
        };

        devices = lib.mapAttrs (_: device: {
            inherit (device) id addresses;
            numConnections = 1;
        }) (lib.filterAttrs (name: _: name != cfg.self) devices);

        folders = lib.mapAttrs' (
            name: folder:
            lib.nameValuePair (folderPath name folder) (
                # Three layers, and the order is the point. Defaults a host may
                # replace come first; folderOptions second, so a host can; the
                # shared contract last, because a folder id or device list that
                # differs between two peers does not fail at build time, it
                # fails at runtime as a folder that will not settle.
                #
                # versioning is a default rather than contract. It used to sit
                # in the contract layer, which silently discarded any host that
                # set it -- Ragnarok asked for staggered and got trashcan with
                # no error anywhere.
                {
                    versioning = {
                        type = "trashcan";
                        params.cleanoutDays = "7";
                    };
                }
                // cfg.folderOptions
                // {
                    label = name;
                    id = folderIds.${name};
                    type = perHost folder "types" cfg.defaultType;
                    devices = lib.subtractLists [ cfg.self ] (members name);
                    ignorePerms = perHost folder "ignorePerms" false;
                }
                // (removeAttrs folder [
                    "ignorePatterns"
                    "ignorePerms"
                    "paths"
                    "types"
                ])
                # Concatenated rather than merged: `//` would let a folder's own
                # patterns replace the shared list instead of adding to it.
                // {
                    ignorePatterns = commonIgnorePatterns ++ (folder.ignorePatterns or [ ]) ++ nestedIgnores name;
                }
            )
        ) hostFolders;
    };
}
