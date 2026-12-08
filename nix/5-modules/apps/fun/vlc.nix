# VLC ################################################################################################################################################
#
# Media player. Hardware decoding is forced off until the session renders on the same GPU that VA-API decodes on, or every video plays back green.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.fun.vlc;
in
{
    options.technet.apps.fun.vlc.enable = lib.mkEnableOption "VLC media player";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home = {
            packages = [
                (pkgs.symlinkJoin {
                    name = "vlc";
                    paths = [ pkgs.vlc ];
                    nativeBuildInputs = [ pkgs.makeWrapper ];
                    postBuild = ''
                        wrapProgram $out/bin/vlc --add-flags "--avcodec-hw=none"
                        entry=$out/share/applications/vlc.desktop
                        source=$(readlink -f $entry)
                        rm $entry
                        substitute $source $entry --replace-fail ${pkgs.vlc}/bin/vlc $out/bin/vlc
                    '';
                })
            ];
            persistence."/Storage/Apps/Fun/VLC".directories = [
                ".cache/vlc"
                ".config/vlc"
                ".local/share/vlc"
            ];
        };
    };
}
