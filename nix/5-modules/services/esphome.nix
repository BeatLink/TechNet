#  ESPHome
#
#  ESPHome builds and flashes the firmware for the ESP8266/ESP8285 devices around
#  the house (bulbs, sockets, presence sensors and the bedroom IR blaster).
#
#  Device configs are declarative: each device's config is the `.nix` file its
#  identity names in `technet.host.esphome.config`, and the hardware profiles
#  and bootstrap image live in nix/6-lib/esphome; all are rendered to YAML at build time and
#  bind-mounted read-only into the dashboard's state directory. Nix is the
#  single source of truth, so the dashboard's *editor* can no longer save
#  changes -- edit the `.nix` files and rebuild instead. Compiling, flashing
#  and OTA all still work from the dashboard as before.
#
#  Bind mounts, not symlinks: ESPHome's dashboard resolves each config path
#  and rejects it if that resolves outside the state directory (a path-
#  traversal guard). A symlink into `/nix/store` fails that check, so every
#  device silently 500s when opened. Bind-mounting a real file over an empty
#  placeholder keeps the path itself inside the state directory while the
#  content still comes from the store.
#
#  The build caches (`.esphome/`, `.platformio/`, `.cache/`) and `secrets.yaml`
#  deliberately stay mutable; only the config files themselves are Nix-owned.

{
    config,
    pkgs,
    lib,
    technetHosts,
    ...
}:
let
    cfg = config.technet.services.esphome;

    esphomeLib = import ../../6-lib/esphome { inherit pkgs lib; };

    stateDir = "/var/lib/esphome";

    # nixpkgs passes `--set` values with their own quotes, so the wrapper exports PROTOCOL_BUFFERS_PYTHON_IMPLEMENTATION='python' and every timezone fails validation.
    esphome = pkgs.esphome.overridePythonAttrs (old: {
        makeWrapperArgs = map (
            arg:
            if arg == "'python'" then
                "python"
            else if arg == "''" then
                ""
            else
                arg
        ) old.makeWrapperArgs;
    });
    esphome-device-builder = pkgs.esphome-device-builder.override { inherit esphome; };

    # `{ "<name>.yaml" = <derivation>; }` for every device and hardware profile.
    # Profiles are `!include`-only building blocks that the dashboard lists like
    # devices; the labels below tell them apart. Compiling a profile directly
    # registers under the upstream package's default hostname, so do not.
    templateFiles = esphomeLib.renderDir ../../6-lib/esphome/templates;
    deviceFiles =
        esphomeLib.renderDir ../../6-lib/esphome/images
        // lib.mapAttrs' (
            name: host:
            lib.nameValuePair "${name}.yaml" (
                esphomeLib.renderConfig name (esphomeLib.loadConfig host.esphome.config)
            )
        ) (lib.filterAttrs (_: host: host.esphome.config != null) technetHosts);
    configFiles = templateFiles // deviceFiles;

    # Dashboard labels, seeded into its metadata sidecar before every start.
    labels = [
        {
            id = "template";
            name = "Template";
            color = "#7e57c2";
            files = lib.attrNames templateFiles;
        }
        {
            id = "device";
            name = "Device";
            color = "#26a69a";
            files = lib.attrNames deviceFiles;
        }
    ];
    labelSeed = pkgs.writeText "esphome-labels.json" (
        builtins.toJSON {
            labels = map (l: { inherit (l) id name color; }) labels;
            files = lib.foldl' (
                acc: l: acc // lib.genAttrs l.files (f: (acc.${f} or [ ]) ++ [ l.name ])
            ) { } labels;
        }
    );
    # Merges the seed into the sidecar by label name, keeping ids the dashboard already gave and any labels a person added.
    labelMerge = pkgs.writeText "esphome-labels.jq" ''
        ($seed[0]) as $s
        | (._labels // []) as $have
        | ($s.labels | map(. as $l | (first($have[] | select((.name | ascii_downcase) == ($l.name | ascii_downcase))) // $l) | .color = $l.color)) as $mine
        | ._labels = ($have | map(select(.id as $i | $mine | any(.id == $i) | not))) + $mine
        | reduce ($s.files | to_entries[]) as $f (
            .;
            .[$f.key].labels = ((.[$f.key].labels // []) + ($f.value | map(. as $n | $mine[] | select((.name | ascii_downcase) == ($n | ascii_downcase)) | .id)) | unique)
          )
    '';

    deviceSecretsFile = "${config.technet.security.sops.path}/esphome-secrets.yaml";

    # The `!secret` names the device configs refer to, read off the encrypted
    # file itself so adding a secret needs no change here. Only the top-level
    # keys are wanted -- `sops:` is the encryption metadata, not a secret.
    deviceSecretKeys = lib.filter (k: k != "sops") (
        lib.concatMap (
            line:
            let
                m = builtins.match "^([a-zA-Z0-9_-]+):.*" line;
            in
            lib.optionals (m != null) m
        ) (lib.splitString "\n" (builtins.readFile deviceSecretsFile))
    );
in
{
    options.technet.services.esphome = {
        enable = lib.mkEnableOption "the ESPHome dashboard with every device's config from its identity";

        port = lib.mkOption {
            type = lib.types.port;
            default = 6052;
            description = "Port the dashboard listens on.";
        };

        domain = lib.mkOption {
            type = lib.types.str;
            default = "esphome.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };
    };

    config = lib.mkIf cfg.enable {
        technet.filesystems.storage.dependents = [ "esphome" ];

        technet.services.nginx.vhosts.esphome = lib.mkIf config.technet.services.nginx.enable {
            inherit (cfg) domain port;
        };
        users.users.esphome.uid = 997;
        users.groups.esphome.gid = 997;
        # Enable the service -------------------------------------------------------------------------------------------------------------------------
        services.esphome = {
            enable = true;
            inherit (cfg) port;
            address = "localhost";
        };

        environment.persistence."/Storage/Services/ESPHome".directories = [ stateDir ];

        # Configure authentiation --------------------------------------------------------------------------------------------------------------------
        # The dashboard's own HTTP credentials, plus the per-device secrets below.
        sops.secrets = {
            esphome_env.sopsFile = "${config.technet.security.sops.path}/esphome.yaml";
        }
        // lib.genAttrs deviceSecretKeys (_: {
            sopsFile = deviceSecretsFile;
            owner = "esphome";
            group = "esphome";
        });

        # esphome 2026.8 moved the dashboard into esphome-device-builder and dropped the `dashboard` subcommand the nixpkgs module still calls
        systemd.services.esphome = {
            # nixpkgs' ninja runs each build step through `sh` found on PATH, and a service's path has no shell.
            path = [
                esphome-device-builder
                pkgs.bash
            ];
            serviceConfig = {
                EnvironmentFile = config.sops.secrets.esphome_env.path;
                ExecStart = lib.mkForce (
                    "${esphome-device-builder}/bin/esphome-device-builder"
                    + " --host ${config.services.esphome.address}"
                    + " --port ${toString config.services.esphome.port}"
                    + " ${stateDir}"
                );
            };
        };

        # Native ESP8266 toolchain -------------------------------------------------------------------------------------------------------------------
        # The compiler ESPHome downloads into the state directory is a generic-linux gcc, so it needs a real loader rather than NixOS's stub-ld.
        programs.nix-ld.enable = true;

        # Device secrets -----------------------------------------------------------------------------------------------------------------------------
        # Each key is decrypted individually and reassembled into the `secrets.yaml`
        # that the `!secret` references in the device configs resolve against.
        sops.templates."esphome-secrets.yaml" = {
            owner = "esphome";
            group = "esphome";
            content = lib.concatMapStringsSep "\n" (
                key: "${key}: ${config.sops.placeholder.${key}}"
            ) deviceSecretKeys;
        };

        # Dashboard labels ---------------------------------------------------------------------------------------------------------------------------
        # The sidecar is the dashboard's own mutable file, so it is merged in place rather than mounted from the store.
        systemd.services.esphome.preStart = ''
            sidecar="${stateDir}/.device-builder.json"
            [ -s "$sidecar" ] || echo '{}' > "$sidecar"
            ${pkgs.jq}/bin/jq --slurpfile seed ${labelSeed} -f ${labelMerge} "$sidecar" > "$sidecar.tmp"
            mv "$sidecar.tmp" "$sidecar"
        '';

        # Device configurations ----------------------------------------------------------------------------------------------------------------------
        # Rendered YAML lives in the store and is bind-mounted onto an empty
        # placeholder file in the state directory, so the config's path stays
        # inside the state directory while its content stays Nix-owned. Files are
        # mounted individually so the build caches alongside them stay writable.
        systemd.tmpfiles.settings."ESPHome" =
            lib.mapAttrs' (
                name: _:
                lib.nameValuePair "${stateDir}/${name}" {
                    f = { }; # Ownership stays unset: the read-only bind mount rejects chown on every re-run.
                }
            ) configFiles
            // {
                "${stateDir}/secrets.yaml"."L+".argument = config.sops.templates."esphome-secrets.yaml".path;
            };

        systemd.mounts = lib.mapAttrsToList (name: drv: {
            what = "${drv}";
            where = "${stateDir}/${name}";
            type = "none";
            options = "bind,ro";
            requires = [ "var-lib-esphome.mount" ];
            after = [ "var-lib-esphome.mount" ];
            wantedBy = [ "esphome.service" ];
            before = [ "esphome.service" ];
        }) configFiles;
    };
}
