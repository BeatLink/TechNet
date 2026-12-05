# Clevis #############################################################################################################################################
#
# Unlocks this host's ZFS datasets and LUKS devices at boot against the tang servers, and the tool that rebinds them when those keys change.
#
# ZFS datasets are unlocked from JWE files carried into the initrd as secrets, retried by the loop below. LUKS devices carry their binding in the
# LUKS2 header instead, and clevis-luks-askpass answers systemd's password prompt whenever tang is reachable, leaving the prompt itself intact.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    tangCfg = config.technet.security.tang;
    clevisCfg = config.technet.security.clevis;
    fsCfg = config.technet.filesystems;

    luksDevices =
        lib.optional (fsCfg.root.backend == "btrfs-luks") "cryptroot"
        ++ lib.optional (fsCfg.data.backend == "btrfs-luks") "cryptstorage"
        ++ clevisCfg.luksDevices;

    # Helpers ----------------------------------------------------------------------------------------------------------------------------------------
    clevisPackage = config.boot.initrd.clevis.package;
    zfs = "${config.boot.zfs.package}/sbin/zfs";
    clevis = "${clevisPackage}/bin/clevis";
    systemd = config.boot.initrd.systemd.package;

    sssConfig = builtins.toJSON {
        t = 1;
        pins.tang = map (url: { inherit url; }) tangCfg.urls;
    };

    jweFile = ds: "${clevisCfg.stateDir}/${builtins.replaceStrings [ "/" ] [ "-" ] ds}.jwe";

    luksDevicePath = name: config.boot.initrd.luks.devices.${name}.device;

    pools = lib.unique (map (ds: lib.head (lib.splitString "/" ds)) clevisCfg.datasets);

    importServices = map (pool: "zfs-import-${pool}.service") pools;

    # ZFS Retry Loop ---------------------------------------------------------------------------------------------------------------------------------
    # Retries every still-locked dataset until they all open, then nudges the import units that were left waiting on a prompt.
    retryScript = ''
        set -u
        remaining="${lib.concatStringsSep " " clevisCfg.datasets}"

        # Restarting an import cancels its outstanding password prompt, so it is only worth doing once something has actually unlocked.
        restart_imports() {
            # Once initrd.target is active the boot has moved on to switch-root, where restarting an import takes sysroot.mount down with it.
            if [ "$(${systemd}/bin/systemctl show -P ActiveState initrd.target 2>/dev/null || echo unknown)" = active ]; then
                echo "clevis-retry: initrd.target is already active, leaving the imports alone"
                return 0
            fi

            for unit in ${lib.concatStringsSep " " importServices}; do
                state="$(${systemd}/bin/systemctl show -P ActiveState "$unit" 2>/dev/null || echo unknown)"
                # Not "active": a unit sitting on a password prompt is activating, and restarting one that already succeeded tears down its mounts.
                case "$state" in
                    activating|failed)
                        echo "clevis-retry: restarting $unit (was $state)"
                        ${systemd}/bin/systemctl restart "$unit" || true
                        ;;
                    *)
                        echo "clevis-retry: $unit is $state, leaving it alone"
                        ;;
                esac
            done

            # Systemd never retries an already-failed job, so targets that failed by dependency have to be started explicitly.
            for unit in zfs-import.target initrd-fs.target; do
                state="$(${systemd}/bin/systemctl show -P ActiveState "$unit" 2>/dev/null || echo unknown)"
                if [ "$state" != active ]; then
                    echo "clevis-retry: starting $unit (was $state)"
                    ${systemd}/bin/systemctl start --no-block "$unit" || true
                fi
            done
        }

        while [ -n "$remaining" ]; do
            unlocked_this_round=false
            still_locked=""
            for ds in $remaining; do
                status="$(${zfs} get -H -o value keystatus "$ds" 2>/dev/null || echo unavailable)"
                if [ "$status" = available ]; then
                    echo "clevis-retry: $ds already unlocked"
                    continue
                fi
                jwe="/etc/clevis/$ds.jwe"
                if [ -r "$jwe" ] && ${clevis} decrypt < "$jwe" | ${zfs} load-key -L prompt "$ds" 2>/dev/null; then
                    echo "clevis-retry: unlocked $ds"
                    unlocked_this_round=true
                    continue
                fi
                still_locked="$still_locked''${still_locked:+ }$ds"
            done
            remaining="$still_locked"

            if [ "$unlocked_this_round" = true ]; then
                restart_imports
            fi

            [ -n "$remaining" ] || break
            sleep ${toString clevisCfg.retryInterval}
        done

        echo "clevis-retry: all clevis datasets unlocked"

        # Always succeed: Restart=on-failure must never turn this into a restart loop.
        exit 0
    '';

    # Rebind Script ----------------------------------------------------------------------------------------------------------------------------------
    # Re-encrypts the host passphrase against the current tang keys: one verified JWE per dataset, and one verified header binding per LUKS device.
    rebindClevis = pkgs.writeShellApplication {
        name = "rebind-clevis";
        runtimeInputs = [
            clevisPackage
            pkgs.cryptsetup
            pkgs.curl
            pkgs.coreutils
            pkgs.gnused
        ];
        text = ''
            set -euo pipefail

            if [ "$(id -u)" -ne 0 ]; then
                echo "rebind-clevis: must run as root" >&2
                exit 1
            fi

            if [ -t 0 ]; then
                read -rsp "rebind-clevis: disk passphrase: " expected
                echo
            else
                expected="$(tr -d '\n')"
            fi

            if [ -z "$expected" ]; then
                echo "rebind-clevis: no passphrase given, refusing" >&2
                exit 1
            fi

            reachable=0
            for url in ${lib.concatStringsSep " " tangCfg.urls}; do
                if curl -sf --max-time 5 "$url/adv" > /dev/null; then
                    echo "rebind-clevis: tang reachable at $url"
                    reachable=$((reachable + 1))
                else
                    echo "rebind-clevis: tang NOT reachable at $url" >&2
                fi
            done

            if [ "$reachable" -eq 0 ]; then
                echo "rebind-clevis: no tang server reachable, aborting" >&2
                exit 1
            fi

            if [ "$reachable" -ne ${toString (builtins.length tangCfg.urls)} ]; then
                echo "rebind-clevis: WARNING - only $reachable of ${toString (builtins.length tangCfg.urls)} tang addresses responded." >&2
                echo "rebind-clevis: unreachable addresses are still bound but unverified." >&2
            fi

            # ZFS datasets: a JWE file each, embedded into the initrd by the next rebuild ------------------------------------------------------------
            ${lib.optionalString (clevisCfg.datasets != [ ]) ''
                install -d -m 0700 -o root -g root "${clevisCfg.stateDir}"
            ''}

            ${lib.concatMapStringsSep "\n" (ds: ''
                if ! printf '%s' "$expected" | ${zfs} load-key -n -L prompt "${ds}" > /dev/null 2>&1; then
                    echo "rebind-clevis: that passphrase does not open ${ds}, refusing to bind it" >&2
                    exit 1
                fi

                tmp="$(mktemp)"
                trap 'rm -f "$tmp"' EXIT

                printf '%s' "$expected" | clevis encrypt sss '${sssConfig}' -y > "$tmp"

                if [ "$(clevis decrypt < "$tmp")" != "$expected" ]; then
                    echo "rebind-clevis: round-trip FAILED for ${ds}, refusing to write" >&2
                    exit 1
                fi

                install -m 0400 -o root -g root "$tmp" "${jweFile ds}"
                rm -f "$tmp"
                trap - EXIT
                echo "rebind-clevis: wrote ${jweFile ds} (${ds})"
            '') clevisCfg.datasets}

            # LUKS devices: a fresh binding in the header, verified against the device before the old bindings are removed ---------------------------
            clevis_slots() {
                clevis luks list -d "$1" 2>/dev/null | sed -n 's/^\([0-9]\+\):.*/\1/p'
            }

            ${lib.concatMapStringsSep "\n" (name: ''
                dev="${luksDevicePath name}"
                if [ ! -b "$dev" ]; then
                    echo "rebind-clevis: ${name}: $dev is not present, cannot rebind it" >&2
                    exit 1
                fi

                previous="$(clevis_slots "$dev" | tr '\n' ' ')"
                printf '%s' "$expected" | clevis luks bind -y -k - -d "$dev" sss '${sssConfig}'

                # The slot bind just added is the one that was not there before
                slot=""
                for candidate in $(clevis_slots "$dev"); do
                    case " $previous " in
                        *" $candidate "*) ;;
                        *) slot="$candidate" ;;
                    esac
                done
                if [ -z "$slot" ]; then
                    echo "rebind-clevis: ${name}: bind reported success but no new slot appeared" >&2
                    exit 1
                fi

                if ! clevis luks pass -d "$dev" -s "$slot" | cryptsetup open --test-passphrase --key-file - "$dev"; then
                    echo "rebind-clevis: ${name}: slot $slot does not open $dev, removing it and refusing to continue" >&2
                    clevis luks unbind -f -d "$dev" -s "$slot"
                    exit 1
                fi
                echo "rebind-clevis: ${name}: bound and verified slot $slot on $dev"

                for old in $previous; do
                    clevis luks unbind -f -d "$dev" -s "$old"
                    echo "rebind-clevis: ${name}: removed the previous binding in slot $old"
                done
            '') luksDevices}

            echo
            echo "rebind-clevis: everything rebound and verified."
            ${lib.optionalString (luksDevices != [ ]) ''
                echo "LUKS bindings live in the headers and are used from the next boot on."
            ''}
            ${lib.optionalString (clevisCfg.datasets != [ ]) ''
                echo "Deploy ${config.networking.hostName} again so its initrd carries the new dataset JWEs."
            ''}
        '';
    };
in
{
    # Options ########################################################################################################################################
    options.technet.security.clevis = {
        enable = lib.mkEnableOption "clevis/tang unlocking of ZFS datasets and LUKS devices at boot";

        rebindTool = {
            enable = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = ''
                    Install rebind-clevis on a host whose unlocking at boot is still
                    off, so a freshly installed host can write its first binding
                    before turning on the feature that reads it. `enable` installs
                    it anyway.

                    The host holds no copy of its passphrase: Odin's rebind-clevis
                    pipes it in from secrets/admin, or it is typed at the prompt.
                '';
            };
        };

        datasets = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default =
                lib.optional (fsCfg.data.backend == "zfs") "data-pool-${config.networking.hostName}/storage"
                ++ lib.optional (fsCfg.root.backend == "zfs") "root-pool-${config.networking.hostName}/root";
            defaultText = lib.literalExpression ''
                the data pool's storage dataset when data.backend is zfs, and the root pool's root dataset when root.backend is zfs
            '';
            description = ''
                ZFS datasets unlocked via clevis at boot, each from a JWE file
                in stateDir that rebind-clevis writes and the initrd embeds.
                The default follows technet.filesystems; override it only for a
                pool outside that layout.
            '';
        };

        luksDevices = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = ''
                Further LUKS devices unlocked via clevis at boot, named as in
                `boot.initrd.luks.devices.<name>`. `cryptroot` and `cryptstorage`
                are added on their own when root.backend or data.backend is
                btrfs-luks, so this lists only drives outside that layout.

                Each carries its own binding as a LUKS2 token, written by
                rebind-clevis with `clevis luks bind`. At boot,
                clevis-luks-askpass answers the device's password prompt from that
                token whenever tang can be reached, while the prompt stays open for
                the console and the initrd sshd.
            '';
        };

        tangConnectTimeout = lib.mkOption {
            type = lib.types.nullOr lib.types.ints.positive;
            default = null;
            description = ''
                Seconds clevis waits to connect to a tang server, in place of its
                built-in 10. Also paces clevis-luks-askpass's retries, so a host
                that often boots off the network unlocks sooner with a shorter one.
            '';
        };

        retryInterval = lib.mkOption {
            type = lib.types.int;
            default = 5;
            description = ''
                Seconds clevis-retry waits between attempts at the datasets still
                locked. Only the ZFS loop reads it: clevis-luks-askpass paces
                itself by the tang connect timeout.

                This is the pause *between* attempts, not the retry period: an
                attempt against an unreachable tang address costs whatever curl's
                connect timeout is, which clevis hardcodes. Shortening this alone
                does not make retries much more frequent unless that timeout is
                shortened too.
            '';
        };

        stateDir = lib.mkOption {
            type = lib.types.str;
            default = "/persistent/etc/clevis";
            description = ''
                Persistent directory holding the dataset JWEs. These are read off
                the running filesystem at nixos-rebuild time and embedded into the
                initrd, so they never enter the Nix store. rebind-clevis writes
                here directly. LUKS devices keep nothing here.
            '';
        };
    };

    config = lib.mkMerge [

        # Guards #####################################################################################################################################
        {
            assertions = [
                {
                    assertion = lib.all (name: lib.hasAttr name config.boot.initrd.luks.devices) luksDevices;
                    message = "technet.security.clevis.luksDevices on ${config.networking.hostName} names a device that boot.initrd.luks.devices does not declare.";
                }
            ];
        }

        # Tang Timeout ###############################################################################################################################
        (lib.mkIf (clevisCfg.tangConnectTimeout != null) {
            boot.initrd.clevis.package = pkgs.clevis.overrideAttrs (old: {
                postPatch = (old.postPatch or "") + ''
                    substituteInPlace src/pins/tang/clevis-decrypt-tang \
                        --replace-fail "--connect-timeout 10" "--connect-timeout ${toString clevisCfg.tangConnectTimeout}"
                '';
            });
        })

        # Rebind Tool ################################################################################################################################
        # Available whether or not boot unlocking is on, so a new host can write its first binding before enabling the feature that consumes it.
        (lib.mkIf (clevisCfg.rebindTool.enable || clevisCfg.enable) {
            environment.systemPackages = [ rebindClevis ];
        })

        # ZFS Boot Unlock ############################################################################################################################
        (lib.mkIf (clevisCfg.enable && clevisCfg.datasets != [ ]) {
            boot.initrd = {
                clevis = {
                    enable = true;
                    useTang = true;
                    devices = lib.genAttrs clevisCfg.datasets (ds: {
                        secretFile = jweFile ds;
                    });
                };

                systemd.services.clevis-retry = {
                    description = "Keep retrying clevis/tang unlock in the background until it succeeds";
                    # Never make this blocking or ordered-before anything: the loop can run forever and would stall the initrd sshd needed to fix that.
                    wantedBy = [ "initrd.target" ];
                    after = [ "systemd-modules-load.service" ];
                    unitConfig = {
                        DefaultDependencies = "no";
                        ConditionPathExists = "/etc/clevis";
                    };
                    serviceConfig = {
                        Type = "simple";
                        Restart = "on-failure";
                        RestartSec = 15;
                    };
                    script = retryScript;
                };
            };
        })

        # LUKS Boot Unlock ###########################################################################################################################
        # nixpkgs' module installs clevis' own askpass path and service units; the only local addition is clevis on the initrd shell's PATH.
        (lib.mkIf (clevisCfg.enable && luksDevices != [ ]) {
            boot.initrd = {
                clevisLuksAskpass = {
                    enable = true;
                    useTang = true;
                    # The module ships systemd-reply-password from config.systemd.package, which nixpkgs patches, so clevis must call that build's copy.
                    package = clevisPackage.override { systemd = config.systemd.package; };
                };

                systemd.extraBin.clevis = clevis; # So `clevis luks list -d ...` works from the initrd sshd when a boot needs looking at

                # Each binding has its own random key, so a cached answer only burns a KDF pass on the other device, and once root opens it is left locked
                luks.devices = lib.genAttrs luksDevices (name: {
                    crypttabExtraOpts = [ "password-cache=no" ];
                });
            };
        })
    ];
}
