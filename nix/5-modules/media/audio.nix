# Audio ##############################################################################################################################################
#
# PipeWire audio with ALSA and PulseAudio compatibility, optionally running system-wide for headless hosts without a user session.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.media.audio;
in
{
    options.technet.media.audio = {
        enable = lib.mkEnableOption "PipeWire audio with ALSA and PulseAudio compatibility";
        systemWide = lib.mkEnableOption "system-wide PipeWire daemon for headless hosts without a user session";
        clientTools.enable = lib.mkEnableOption "PulseAudio CLI tools (pactl), sox, and WirePlumber state persistence";
        user = lib.mkOption {
            type = lib.types.str;
            default = "beatlink";
            description = "User for WirePlumber persistence and client audio packages.";
        };
    };

    config = lib.mkIf cfg.enable (
        lib.mkMerge [
            {
                security.rtkit.enable = true;
                services = {
                    pulseaudio.enable = false;
                    pipewire = {
                        enable = true;
                        alsa = {
                            enable = true;
                            support32Bit = true;
                        };
                        pulse.enable = true;
                        systemWide = cfg.systemWide;
                    };
                };
            }

            (lib.mkIf cfg.clientTools.enable {
                services.pipewire.wireplumber.enable = true;

                # PipeWire's pulse server has no client tools of its own, and Steam shells out to pactl to find the audio devices.
                environment.systemPackages = [ pkgs.pulseaudio ];

                home-manager.users.${cfg.user} =
                    { pkgs, ... }:
                    {
                        home = {
                            packages = with pkgs; [ sox ];
                            persistence = {
                                "/Storage/Apps/Tools/Sox".directories = [ ];
                                "/Storage/Apps/System/Pipewire".directories = [ ".local/state/wireplumber" ];
                            };
                        };
                    };
            })
        ]
    );
}
