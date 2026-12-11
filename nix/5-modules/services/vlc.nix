# VLC ################################################################################################################################################
#
# Headless VLC media player exposing a loopback telnet interface for Home Assistant audio playback over PipeWire.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.vlc;
in
{
    options.technet.services.vlc = {
        enable = lib.mkEnableOption "headless VLC audio player for Home Assistant";

        user = lib.mkOption {
            type = lib.types.str;
            default = "beatlink";
            description = "User account running the headless VLC service.";
        };

        readOnlyPaths = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [
                "/Storage/Files/15-Fun/Music"
                "/Storage/Files/15-Fun/Sounds"
            ];
            description = "Audio directories exposed read-only to the sandboxed VLC service.";
        };
    };

    config = lib.mkIf cfg.enable {
        technet.filesystems.storage.dependents = [ "vlc-audio" ];
        sops.secrets.vlc_env.sopsFile = "${config.technet.security.sops.path}/vlc.yaml";

        systemd.services.vlc-audio = {
            description = "Headless VLC Media Player for Playing Audio from Home Assistant";
            after = [
                "network.target"
                "pipewire.service"
            ];
            wants = [
                "network.target"
                "pipewire.service"
            ];

            serviceConfig = {
                Type = "simple";
                User = cfg.user;
                Group = "audio";
                EnvironmentFile = config.sops.secrets.vlc_env.path;
                ExecStart = ''
                    ${pkgs.vlc}/bin/vlc \
                      -I telnet \
                      --telnet-host 127.0.0.1 \
                      --telnet-password "$VLC_TELNET_PASSWORD" \
                      --no-video \
                      --aout pipewire
                '';
                Restart = "always";
                NoNewPrivileges = true;
                PrivateTmp = true;
                ProtectSystem = "full";
                ProtectHome = "read-only";
                ProtectClock = true;
                ProtectKernelTunables = true;
                ProtectKernelModules = true;
                ProtectControlGroups = true;
                RestrictNamespaces = true;
                RestrictRealtime = true;
                RestrictSUIDSGID = true;
                RestrictAddressFamilies = [
                    "AF_UNIX"
                    "AF_INET"
                ];
                LockPersonality = true;
                CapabilityBoundingSet = "";
                AmbientCapabilities = "";
                SystemCallArchitectures = "native";
                SystemCallFilter = [
                    "@system-service"
                    "~@privileged"
                ];
                ReadOnlyPaths = cfg.readOnlyPaths;
            };
            wantedBy = [ "multi-user.target" ];
        };
    };
}
