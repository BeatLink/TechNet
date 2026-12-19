# Home Assistant Sound Player ########################################################################################################################
#
# Idle mpv on the system-wide PipeWire, driven over its JSON IPC socket by Home Assistant shell commands for alarm and wake-up sounds.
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

    # Plays a base64-encoded media-source id or absolute path at a volume of 0-100 with repeat off, one or all, or stops playback.
    soundPlayer = pkgs.writeShellApplication {
        name = "home-assistant-sound";
        runtimeInputs = with pkgs; [
            coreutils
            jq
            socat
        ];
        text = ''
            send() {
                local expected=$1
                shift
                printf '%s\n' "$@" \
                    | socat -t 1 - UNIX-CONNECT:${socket} \
                    | jq -se --argjson n "$expected" '[.[] | select(has("error"))] | length == $n and all(.error == "success")' >/dev/null
            }

            case ''${1-} in
                play)
                    id=$(printf '%s' "$2" | base64 -d)
                    volume=$3
                    repeat=$4
                    id=''${id#media-source://media_source/}
                    case $id in
                        *..*) echo "refusing path with ..: $id" >&2; exit 2 ;;
                        sounds/*) path="${cfg.soundsDir}/''${id#sounds/}" ;;
                        music/*) path="${cfg.musicDir}/''${id#music/}" ;;
                        /*) path=$id ;;
                        *) echo "unknown media: $id" >&2; exit 2 ;;
                    esac
                    [[ -f $path ]] || { echo "no such file: $path" >&2; exit 2; }
                    [[ $volume =~ ^[0-9]+$ && $volume -le 100 ]] || { echo "volume must be 0-100: $volume" >&2; exit 2; }
                    case $repeat in
                        off) loopFile=no loopPlaylist=no ;;
                        one) loopFile=inf loopPlaylist=no ;;
                        all) loopFile=no loopPlaylist=inf ;;
                        *) echo "repeat must be off, one or all: $repeat" >&2; exit 2 ;;
                    esac
                    # mpv's volume is cubic, so 5 is -78 dB; the cube root makes the percentage a linear gain
                    mpvVolume=$(jq -n --argjson v "$volume" '100 * pow($v / 100; 1 / 3)')
                    send 4 \
                        "$(jq -nc --argjson v "$mpvVolume" '{command: ["set_property", "volume", $v]}')" \
                        "$(jq -nc --arg l "$loopFile" '{command: ["set_property", "loop-file", $l]}')" \
                        "$(jq -nc --arg l "$loopPlaylist" '{command: ["set_property", "loop-playlist", $l]}')" \
                        "$(jq -nc --arg p "$path" '{command: ["loadfile", $p, "replace"]}')"
                    ;;
                stop)
                    send 1 '{"command": ["stop"]}'
                    ;;
                *)
                    echo "usage: home-assistant-sound play <base64 media> <volume> <off|one|all> | stop" >&2
                    exit 2
                    ;;
            esac
        '';
    };
in
{
    options.technet.services.homeAssistant.soundPlayer = {
        enable = lib.mkEnableOption "an idle mpv that Home Assistant plays sounds through over JSON IPC";

        soundsDir = lib.mkOption {
            type = lib.types.str;
            default = "/Storage/Files/15-Fun/Sounds";
            description = "Directory behind media-source ids starting with sounds/.";
        };

        musicDir = lib.mkOption {
            type = lib.types.str;
            default = "/Storage/Files/15-Fun/Music";
            description = "Directory behind media-source ids starting with music/.";
        };
    };

    config = lib.mkIf (config.technet.services.homeAssistant.enable && cfg.enable) {
        technet.filesystems.storage.dependents = [ "home-assistant-sound" ];

        services.home-assistant.config.shell_command = {
            sound_play = "${lib.getExe soundPlayer} play {{ media | base64_encode }} {{ volume | int }} {{ repeat }}";
            sound_stop = "${lib.getExe soundPlayer} stop";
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

                ReadOnlyPaths = [
                    cfg.soundsDir
                    cfg.musicDir
                ];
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
