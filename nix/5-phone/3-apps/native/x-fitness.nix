# X-Fitness ##########################################################################################################################################
#
# The workout, diet and body tracker built in /Storage/Files/Projects/X-Tech-Laboratories/X-Fitness, run by X-WebView on the system WebKit,
# since Chromium cannot draw on this phone's GLES 2.0 GPU.
#
{ inputs, pkgs, ... }:
{
    environment.systemPackages = [ inputs.x-fitness.packages.${pkgs.stdenv.hostPlatform.system}.webview ];

    home-manager.users.beatlink = {
        # Its data and settings, and the page's own storage, which the home rollback would otherwise blank.
        home.persistence."/Storage/Apps/Core/X-Fitness".directories = [
            ".config/x-fitness"
            ".local/share/x-fitness"
        ];
    };
}
