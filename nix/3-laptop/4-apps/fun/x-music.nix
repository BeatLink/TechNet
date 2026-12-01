# X-Music ############################################################################################################################################
#
# The music player built in /Storage/Files/Projects/X-Tech-Laboratories/X-Music, installed from its GitHub flake as a launcher entry. It plays
# through mpv and syncs its library with the X-Music server on Heimdall.
#
{ inputs, ... }:
{
    home-manager.users.beatlink =
        { pkgs, ... }:
        {
            home = {
                packages = [
                    inputs.x-music.packages.${pkgs.stdenv.hostPlatform.system}.desktop
                ];

                # The library database lives here, and the home rollback would otherwise blank it.
                persistence."/Storage/Apps/Fun/X-Music" = {
                    directories = [
                        ".config/x-music"
                    ];
                };
            };
        };
}
