{ config, lib, ... }:
let
    cfg = config.technet.apps.waypipeApps;
in
{
    config = lib.mkIf cfg.enable (
        # VLC on Heimdall, displayed here over waypipe, with the sound carried back to this phone.
        #
        # VLC's single-instance check is a D-Bus name and each waypipe session runs a dbus-daemon of its own,
        # so a launch always starts its own process. Heimdall's wrapper forces --avcodec-hw=none, so nothing
        # about decoding has to be restated here.
        #
        {
            technet.services.waypipe.apps.vlc-heimdall = {
                title = "VLC (Heimdall)";
                host = "${cfg.server}-waypipe";
                icon = ./vlc.png; # A copy, so the phone does not carry VLC in its closure for one PNG
                categories = [
                    "AudioVideo"
                    "Video"
                    "Player"
                ];

                audio = true; # waypipe carries Wayland alone, so without this every video plays out of Heimdall
                audioLatency = 400; # Sized for mobile data, where the round trip has swung between 65ms and 334ms

                command = [ "vlc" ];

                # VLC is Qt, so GDK_BACKEND does nothing for it
                environment.QT_QPA_PLATFORM = "wayland";
            };
        }
    );
}
