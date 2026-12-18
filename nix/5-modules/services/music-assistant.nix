# Music Assistant ####################################################################################################################################
#
# Music Assistant server with a loopback squeezelite player on the system-wide PipeWire, for Home Assistant audio playback.
#

{
    config,
    lib,
    ...
}:
let
    cfg = config.technet.services.musicAssistant;
in
{
    options.technet.services.musicAssistant = {
        enable = lib.mkEnableOption "Music Assistant with a local squeezelite player";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "music-assistant.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 8095;
            description = "Loopback HTTP port for the Music Assistant web UI and API.";
        };

        playerName = lib.mkOption {
            type = lib.types.str;
            default = config.networking.hostName;
            description = "Name squeezelite reports to Music Assistant.";
        };
    };

    config = lib.mkIf cfg.enable {
        technet.filesystems.storage.dependents = [ "music-assistant" ];

        services = {
            music-assistant = {
                enable = true;
                providers = [ "squeezelite" ];
            };

            squeezelite = {
                enable = true;
                name = cfg.playerName;
                mutableName = false;
                pulseaudio.enable = true;
                # Pinned to loopback so squeezelite skips broadcast discovery
                extraArgs = "-s 127.0.0.1";
            };
        };

        systemd.services.squeezelite = {
            after = [ "music-assistant.service" ];
            wants = [ "music-assistant.service" ];
        };

        # The private path, not /var/lib/music-assistant: DynamicUser owns /var/lib/private/music-assistant and leaves the shorter path as a symlink.
        environment.persistence."/Storage/Services/Music-Assistant".directories = [
            "/var/lib/private/music-assistant"
        ];

        technet.services.nginx.vhosts.music-assistant = lib.mkIf config.technet.services.nginx.enable {
            inherit (cfg) domain port;
            authelia = config.technet.services.authelia.enable;
        };
    };
}
