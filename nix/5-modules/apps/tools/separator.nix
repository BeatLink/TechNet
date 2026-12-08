# App Separator ######################################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.tools.separator;
in
{
    options.technet.apps.tools.separator.enable = lib.mkEnableOption "App Separator panel utility";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home = {
            packages = [ inputs.app-separators.packages.${pkgs.stdenv.hostPlatform.system}.default ];
            persistence."/Storage/Apps/Tools/App-Separator".directories = [
                ".local/share/applications/app-separator"
            ];
        };
    };
}
