{ config, lib, ... }:
let
    cfg = config.technet.apps.waypipeApps;
in
{
    config = lib.mkIf cfg.enable (
        # Home Assistant
        #
        # The dashboard as a kiosk window. Kiosk is a process-wide flag once set, so
        # this shares a profile with the other dashboard rather than with the browser,
        # whose windows would otherwise come up fullscreen after this one had run.
        #
        {
            technet.services.waypipe.apps.home-assistant = {
                title = "Home Assistant";
                host = "${cfg.server}-waypipe";
                icon = ./home-assistant.png;

                command = [
                    "firefox"
                    "--profile"
                    "/Storage/PhoneApps/Firefox/${cfg.profile}/Kiosk"
                    "--kiosk"
                    "--new-window"
                    "https://home-assistant.heimdall.technet"
                ];

                # Pinned so the toolkit takes waypipe's display rather than probing for another
                environment.GDK_BACKEND = "wayland";
            };
        }
    );
}
