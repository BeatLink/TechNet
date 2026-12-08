# FreeTube ###########################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.fun.freetube;
in
{
    options.technet.apps.fun.freetube.enable = lib.mkEnableOption "FreeTube YouTube desktop client";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home = {
            packages = [
                (pkgs.symlinkJoin {
                    name = "freetube";
                    paths = [ pkgs.freetube ];
                    nativeBuildInputs = [ pkgs.makeWrapper ];
                    # NIXOS_OZONE_WL gets the wrapper as far as the decorations and the IME, but it adds no ozone platform at all, so Electron still picks X11
                    postBuild = ''
                        wrapProgram $out/bin/freetube --add-flags "--ozone-platform-hint=auto"
                    '';
                })
            ];
            persistence."/Storage/Apps/Fun/FreeTube".directories = [ ".config/FreeTube" ];
        };
    };
}
