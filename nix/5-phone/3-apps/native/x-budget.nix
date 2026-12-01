# X-Budget ###########################################################################################################################################
#
# The budget and monthly transactions app built in /Storage/Files/Projects/X-Tech-Laboratories/X-Budget, run by X-WebView on the system WebKit,
# since Chromium cannot draw on this phone's GLES 2.0 GPU.
#
{ inputs, pkgs, ... }:
{
    environment.systemPackages = [ inputs.x-budget.packages.${pkgs.stdenv.hostPlatform.system}.webview ];

    home-manager.users.beatlink = {
        # Its data and settings, and the page's own storage, which the home rollback would otherwise blank.
        home.persistence."/Storage/Apps/Core/X-Budget".directories = [
            ".config/x-budget"
            ".local/share/x-budget"
        ];
    };
}
