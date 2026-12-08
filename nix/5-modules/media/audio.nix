# Audio ##############################################################################################################################################
#
# PipeWire audio with ALSA and PulseAudio compatibility, optionally running system-wide for headless hosts without a user session.
#

{ config, lib, ... }:
let
    cfg = config.technet.media.audio;
in
{
    options.technet.media.audio = {
        enable = lib.mkEnableOption "PipeWire audio with ALSA and PulseAudio compatibility";
        systemWide = lib.mkEnableOption "system-wide PipeWire daemon for headless hosts without a user session";
    };

    config = lib.mkIf cfg.enable {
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
    };
}
