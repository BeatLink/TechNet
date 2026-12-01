# X-Stream ###########################################################################################################################################
#
# The private YouTube client built in /Storage/Files/Projects/X-Tech-Laboratories/X-Stream, installed from its GitHub flake as a launcher entry.
#
{ inputs, ... }:
{
    home-manager.users.beatlink =
        { pkgs, ... }:
        {
            home = {
                packages = [ inputs.x-stream.packages.${pkgs.stdenv.hostPlatform.system}.desktop ];

                # Its data lives here, and the home rollback would otherwise blank it.
                persistence."/Storage/Apps/Core/X-Stream" = {
                    directories = [
                        ".config/x-stream"
                    ];
                };
            };
        };
}
