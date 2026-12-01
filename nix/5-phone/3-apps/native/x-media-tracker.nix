# X-Media-Tracker ####################################################################################################################################
#
# The movie, TV, book and game tracker built in /Storage/Files/Projects/X-Tech-Laboratories/X-Media-Tracker, run by X-WebView on the system WebKit,
# since Chromium cannot draw on this phone's GLES 2.0 GPU.
#
{ inputs, pkgs, ... }:
{
    environment.systemPackages = [ inputs.x-media-tracker.packages.${pkgs.stdenv.hostPlatform.system}.webview ];

    home-manager.users.beatlink = {
        # Its data and settings, and the page's own storage, which the home rollback would otherwise blank.
        home.persistence."/Storage/Apps/Core/X-Media-Tracker".directories = [
            ".config/x-media-tracker"
            ".local/share/x-media-tracker"
        ];
    };
}
