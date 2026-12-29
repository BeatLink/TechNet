# Attic ##############################################################################################################################################
#
# TechNet binary cache server with SQLite dedup indexing and a daily garbage-collection drain that replaces atticd's 500-chunk built-in collector.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.attic;

    atticdConfig = (pkgs.formats.toml { }).generate "server.toml" config.services.atticd.settings;
    db = "/var/lib/atticd/server.db";
    store = "/var/lib/atticd/storage";

    # Counts the chunks marked for deletion whose files are still to be removed.
    pending = ''sqlite3 -readonly ${db} "select count(*) from chunk where state = 'D'"'';

    kernel = inputs.pinephone-kernel.packages.aarch64-linux.linux-pinephone-megi;

    # Discarding the context yields the paths as plain strings, so Heimdall's own closure does not gain an aarch64 kernel it would have to build.
    kernelPaths = lib.concatStringsSep " " (
        map (name: builtins.unsafeDiscardStringContext kernel.${name}.outPath) kernel.outputs
    );

    releases = "https://github.com/BeatLink/PinePhoneKernel/releases";
    releaseUrl = "${releases}/download/cache-${inputs.pinephone-kernel.rev}/binary-cache.tar.zst";
    latestReleaseUrl = "${releases}/latest/download/binary-cache.tar.zst";

    cacheKey = "pinephone-kernel-1:Bh9JYKdNDBNwefy+ZrjHKjVUR453bPDXRMZ+kO9K33w=";
in
{
    options.technet.services.attic = {
        enable = lib.mkEnableOption "Attic Nix binary cache server";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "attic.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 9400;
            description = "Loopback HTTP port for atticd.";
        };

        zfsDataset = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Optional dedicated ZFS dataset (e.g. sync=disabled, recordsize=16K) mounted at /Storage/Services/Attic.";
        };

        gc.enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Run the daily attic-gc drain service and timer.";
        };

        pinephoneKernelMirror.enable = lib.mkEnableOption "daily mirroring of the PinePhone kernel release asset into Attic";

        packetTracerMirror.enable = lib.mkEnableOption "daily pushing of the hand-downloaded Packet Tracer installers into Attic";
    };

    config = lib.mkIf cfg.enable (
        lib.mkMerge [
            {
                technet.filesystems.storage.dependents = [ "atticd" ];
                services.x-nix-agent.switchCommands.healthCommands.atticd =
                    lib.mkIf config.technet.services.xNix.agent.enable "systemctl is-active --quiet atticd.service";
            }

            # Server #################################################################################################################################
            {
                # RS256 key atticd signs its JWTs with; replacing it invalidates every token already handed out.
                sops.secrets.attic_env.sopsFile = "${config.technet.security.sops.path}/attic.yaml";

                # The module installs only the atticadm wrapper; creating caches and reading keys is the client's job.
                environment.systemPackages = [ pkgs.attic-client ];

                # Heimdall pushes too, so X-Nix's nightly builds of every host land in the cache rather than only in Heimdall's own store.
                technet.system.nix.attic.push.enable = true;

                # X-Nix's TechNet cache pushes each build with this host's token, as Heimdall's agent.
                sops.secrets.attic_push_token = lib.mkIf config.technet.services.xNix.agent.enable {
                    group = "x-nix-agent";
                    mode = "0440";
                };

                services.atticd = {
                    enable = true;
                    environmentFile = config.sops.secrets.attic_env.path;
                    settings = {
                        listen = "127.0.0.1:${toString cfg.port}";
                        allowed-hosts = [ cfg.domain ];
                        api-endpoint = "https://${cfg.domain}/";
                        compression.type = "zstd";
                        garbage-collection = {
                            interval = "0s"; # Off: attic-gc drains the backlog daily, since this one stops at 500 chunks and locks the database at every start
                            default-retention-period = "30 days";
                        };
                    };
                };

                technet.services.nginx.vhosts.attic = lib.mkIf config.technet.services.nginx.enable {
                    inherit (cfg) domain port;
                    extraConfig = {
                        # A NAR upload is a single unbounded PUT, so it must neither be capped nor spooled to disk before atticd sees it.
                        extraConfig = ''
                            client_max_body_size 0;
                            proxy_request_buffering off;
                            # atticd answers only once a NAR is compressed and chunked onto the pool, which for a large CUDA library takes minutes, not 60s.
                            proxy_read_timeout 30m;
                            proxy_send_timeout 30m;
                            # Load-bearing: at nginx's default 60s, a client that pauses reading while it writes to slow storage gets a truncated NAR.
                            send_timeout 30m;
                        '';
                    };
                };

                # Without statistics SQLite scans every chunk on each dedup lookup, which starves atticd's one connection, so give it some at every start.
                systemd.services.atticd.path = [ pkgs.sqlite ];
                systemd.services.atticd.preStart = ''
                    db=${db}
                    if [ -e "$db" ] && [ -n "$(sqlite3 "$db" "select name from sqlite_master where name = 'nar'")" ]; then
                        sqlite3 "$db" 'create index if not exists "technet-nar-hash" on nar (nar_hash); analyze;'
                    fi
                '';

                # Its own hand-made dataset with sync=disabled and recordsize=16K for SQLite on SMR disks.
                fileSystems."/Storage/Services/Attic" = lib.mkIf (cfg.zfsDataset != null) {
                    device = cfg.zfsDataset;
                    fsType = "zfs";
                    options = [
                        "zfsutil"
                        "nofail"
                    ];
                    neededForBoot = true;
                };
                systemd.services.atticd.unitConfig.RequiresMountsFor = [ "/Storage/Services/Attic" ];

                # The private path, not /var/lib/atticd: DynamicUser owns /var/lib/private/atticd and leaves the shorter path as a symlink.
                environment.persistence."/Storage/Services/Attic".directories = [ "/var/lib/private/atticd" ];

                # Cache contents are reproducible and large; the marker keeps X-Backups' `exclude_if_present` from pulling them into the repo.
                systemd.tmpfiles.settings."Attic" = {
                    "/Storage/Services/Attic".d = {
                        user = "root";
                        group = "root";
                        mode = "0755";
                    };
                    "/Storage/Services/Attic/.nobackup".f = {
                        user = "root";
                        group = "root";
                        mode = "0644";
                    };
                };
            }

            # Garbage Collection #####################################################################################################################
            (lib.mkIf cfg.gc.enable {
                systemd.services.attic-gc = {
                    description = "Collect the Attic cache's garbage until none is left";
                    after = [ "atticd.service" ];
                    unitConfig.RequiresMountsFor = [ "/Storage/Services/Attic" ];

                    path = [
                        config.services.atticd.package
                        pkgs.sqlite
                        pkgs.gnugrep
                    ];

                    environment.RUST_LOG = "info";

                    script = ''
                        locked=0

                        for pass in $(seq 1 1000); do
                            # attic retries a chunk whose file is already gone forever, so an empty stand-in lets its own delete succeed.
                            sqlite3 -readonly ${db} "select json_extract(remote_file, '$.Local.name') from chunk where state = 'D'" |
                                while read -r name; do
                                    file=${store}/''${name:0:1}/''${name:0:2}/$name
                                    [ -e "$file" ] || { mkdir -p "''${file%/*}" && : > "$file"; }
                                done

                            if ! out=$(atticd -f ${atticdConfig} --mode garbage-collector-once 2>&1); then
                                if grep -q "database is locked" <<< "$out" && [ $((locked += 1)) -lt 20 ]; then
                                    echo "pass $pass: database busy, retrying"
                                    sleep 15
                                    continue
                                fi
                                echo "$out"
                                exit 1
                            fi
                            locked=0

                            deleted=$(grep -o "Deleted [0-9]* orphan chunks" <<< "$out" | grep -o "[0-9]*" || echo 0)
                            left=$(${pending})
                            echo "pass $pass: deleted $deleted chunks, $left left"

                            [ "$left" = 0 ] && exit 0
                            if [ "$deleted" = 0 ]; then
                                echo "$out"
                                exit 1
                            fi
                        done

                        echo "still $(${pending}) chunks left after 1000 passes"
                        exit 1
                    '';

                    serviceConfig = {
                        Type = "oneshot";
                        DynamicUser = true;
                        User = config.services.atticd.user;
                        Group = config.services.atticd.group;
                        StateDirectory = "atticd";
                        EnvironmentFile = config.services.atticd.environmentFile;

                        Nice = 19;
                        IOSchedulingClass = "idle";
                        TimeoutStartSec = "6h";
                    };
                };

                # X-Nix's TechNet cache shows this unit's last run and starts it with Collect now.
                services.x-nix-agent.hostUnits = [ "attic-gc.service" ];

                systemd.timers.attic-gc = {
                    description = "Daily drain of the Attic cache's garbage";
                    wantedBy = [ "timers.target" ];

                    timerConfig = {
                        OnCalendar = "*-*-* 03:00:00"; # Clear of X-Monitor's builds from 04:00, whose pushes would contend for the database
                        Persistent = true;
                        RandomizedDelaySec = "15m";
                    };
                };
            })

            # PinePhone Kernel Mirror ################################################################################################################
            # Unpacks megi's prebuilt kernel from its GitHub release asset and pushes it into Attic, so the fleet substitutes it from Heimdall.
            (lib.mkIf cfg.pinephoneKernelMirror.enable {
                systemd.services.pinephone-kernel-mirror = {
                    description = "Mirror the PinePhone kernel into the Attic binary cache";
                    after = [
                        "network-online.target"
                        "atticd.service"
                    ];
                    wants = [ "network-online.target" ];
                    startAt = "daily";
                    path = with pkgs; [
                        attic-client
                        curl
                        gnutar
                        nix
                        zstd
                    ];
                    environment.XDG_CONFIG_HOME = config.technet.system.nix.attic.push.configDir;
                    serviceConfig = {
                        Type = "oneshot";
                        CacheDirectory = "pinephone-kernel-mirror";
                    };
                    script = ''
                        if nix path-info ${kernelPaths} > /dev/null 2>&1; then
                            echo "kernel already in the local store, skipping the download"
                        else
                            archive="$CACHE_DIRECTORY/binary-cache.tar.zst"
                            unpacked="$CACHE_DIRECTORY/binary-cache"
                            rm -rf "$unpacked" && mkdir -p "$unpacked"
                            # A commit whose CI did not run has no release of its own; nix copy still refuses a newest release without these exact paths.
                            curl -fsSL -o "$archive" ${releaseUrl} || curl -fsSL -o "$archive" ${latestReleaseUrl}
                            tar -x --zstd -f "$archive" -C "$unpacked"
                            nix copy --from "file://$unpacked" --extra-trusted-public-keys "${cacheKey}" ${kernelPaths}
                            rm -rf "$unpacked" "$archive"
                        fi

                        attic push technet ${kernelPaths}
                    '';
                };

                # A missed run has to catch up: the paths change whenever the flake input moves, and the phone cannot be rebuilt until they are mirrored.
                systemd.timers.pinephone-kernel-mirror.timerConfig = {
                    Persistent = true;
                    RandomizedDelaySec = "1h";
                    # Without it every switch re-rolls the delay and can fire the mirror mid-switch, which fails the switch.
                    FixedRandomDelay = true;
                };
            })

            # Packet Tracer Mirror ###################################################################################################################
            # Adds every Packet Tracer installer in build_artifacts to the store, roots it there and keeps it in Attic (docs/odin.md).
            (lib.mkIf cfg.packetTracerMirror.enable {
                systemd.services.packet-tracer-mirror = {
                    description = "Mirror the Packet Tracer installers into the Attic binary cache";
                    after = [
                        "network-online.target"
                        "atticd.service"
                    ];
                    wants = [ "network-online.target" ];
                    unitConfig.RequiresMountsFor = [ "/Storage/Services/Attic" ];
                    startAt = "daily";
                    path = with pkgs; [
                        attic-client
                        curl
                        nix
                    ];
                    environment.XDG_CONFIG_HOME = config.technet.system.nix.attic.push.configDir;
                    serviceConfig.Type = "oneshot";
                    script = ''
                        shopt -s nullglob
                        installers=(/Storage/Services/Attic/build_artifacts/CiscoPacketTracer_*.deb)

                        if [ ''${#installers[@]} = 0 ]; then
                            echo "no Packet Tracer installer in build_artifacts, nothing to push"
                            exit 0
                        fi

                        store_paths=()
                        for installer in "''${installers[@]}"; do
                            version=''${installer##*/CiscoPacketTracer_}
                            version=''${version%%_*}
                            store_path=$(nix-store --add-fixed sha256 "$installer")
                            nix-store --add-root "/nix/var/nix/gcroots/packet-tracer-deb-$version" --indirect --realise "$store_path"
                            store_paths+=("$store_path")
                        done

                        attic push technet "''${store_paths[@]}"

                        # Load-bearing: a push does not count as a use, and Attic drops a path that goes unused for its retention period.
                        cache_url=https://${cfg.domain}/technet
                        for store_path in "''${store_paths[@]}"; do
                            store_name=''${store_path##*/}
                            narinfo=$(curl -fsS "$cache_url/''${store_name%%-*}.narinfo")
                            url_line=$(grep "^URL: " <<< "$narinfo")
                            curl -fsS --head -o /dev/null "$cache_url/''${url_line#URL: }"
                            echo "refreshed $store_name in the cache"
                        done
                    '';
                };

                systemd.timers.packet-tracer-mirror.timerConfig = {
                    Persistent = true;
                    RandomizedDelaySec = "1h";
                    # Without it every switch re-rolls the delay and can fire the mirror mid-switch, which fails the switch.
                    FixedRandomDelay = true;
                };
            })
        ]
    );
}
