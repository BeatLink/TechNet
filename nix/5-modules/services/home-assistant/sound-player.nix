# Home Assistant Sound Player ########################################################################################################################
#
# Idle mpv on the system-wide PipeWire, exposed to Home Assistant as a media player through oxan/home-assistant-mpv over its JSON IPC socket.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.homeAssistant.soundPlayer;
    runtimeDir = "home-assistant-sound";
    socket = "/run/${runtimeDir}/mpv.sock";

    mpvComponent = pkgs.buildHomeAssistantComponent rec {
        owner = "oxan";
        domain = "mpv";
        version = "0.2.0";

        src = pkgs.fetchFromGitHub {
            owner = "oxan";
            repo = "home-assistant-mpv";
            tag = "v${version}";
            hash = "sha256-YXmkt5R31FTvepaGoaUvS/8PMWPZAOoOlyXmjD9h83o=";
        };

        # Upstream breaks on HA's now private, async MediaSourceItem._async_media_source and on mpv's null duration when idle
        postPatch = ''
            substituteInPlace custom_components/mpv/media_player.py \
                --replace-fail "item.async_media_source()  # contrary to its name, this function is not async" \
                "await item._async_media_source()" \
                --replace-fail "self._attr_media_duration = round(value)" \
                "self._attr_media_duration = None if value is None else round(value)"
        '';
    };
in
{
    options.technet.services.homeAssistant.soundPlayer = {
        enable = lib.mkEnableOption "an idle mpv that Home Assistant plays sounds through as a media player";

        name = lib.mkOption {
            type = lib.types.str;
            default = "Speaker";
            description = "Media player name in Home Assistant; the entity is media_player.<name in snake case>.";
        };

        mediaDirs = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [
                "/Storage/Files/15-Fun/Sounds"
                "/Storage/Files/15-Fun/Music"
            ];
            description = "Directories mpv may read, matching Home Assistant's local media_dirs.";
        };
    };

    config = lib.mkIf (config.technet.services.homeAssistant.enable && cfg.enable) {
        technet.filesystems.storage.dependents = [ "home-assistant-sound" ];

        services.home-assistant = {
            customComponents = [ mpvComponent ];
            config.media_player = [
                {
                    platform = "mpv";
                    inherit (cfg) name;
                    server.path = socket;
                    # mpv has no network, so it must open local media by path instead of through Home Assistant's HTTP server
                    proxy_media = false;
                }
            ];
        };

        systemd.services.home-assistant-sound = {
            description = "Idle mpv that Home Assistant plays sounds through";
            after = [ "pipewire.service" ];
            wants = [ "pipewire.service" ];
            wantedBy = [ "multi-user.target" ];
            environment.PIPEWIRE_RUNTIME_DIR = "/run/pipewire";

            serviceConfig = {
                ExecStart = lib.concatStringsSep " " [
                    (lib.getExe pkgs.mpv)
                    "--idle=yes"
                    "--no-config"
                    "--no-terminal"
                    "--no-video"
                    "--ao=pipewire"
                    "--input-ipc-server=${socket}"
                ];
                User = "hass";
                Group = "hass";
                SupplementaryGroups = [ "pipewire" ];
                RuntimeDirectory = runtimeDir;
                RuntimeDirectoryMode = "0700";
                Restart = "always";

                ReadOnlyPaths = cfg.mediaDirs;
                PrivateNetwork = true;
                PrivateTmp = true;
                PrivateDevices = true;
                ProtectSystem = "strict";
                ProtectHome = true;
                ProtectClock = true;
                ProtectHostname = true;
                ProtectKernelLogs = true;
                ProtectKernelModules = true;
                ProtectKernelTunables = true;
                ProtectControlGroups = true;
                ProtectProc = "invisible";
                NoNewPrivileges = true;
                RestrictNamespaces = true;
                RestrictRealtime = true;
                RestrictSUIDSGID = true;
                RestrictAddressFamilies = [ "AF_UNIX" ];
                LockPersonality = true;
                CapabilityBoundingSet = "";
                SystemCallArchitectures = "native";
                SystemCallFilter = [
                    "@system-service"
                    "~@privileged"
                ];
            };
        };
    };
}
