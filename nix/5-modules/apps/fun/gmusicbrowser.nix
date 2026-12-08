# gmusicbrowser ######################################################################################################################################

{
    config,
    inputs,
    lib,
    ...
}:
let
    cfg = config.technet.apps.fun.gmusicbrowser;
in
{
    options.technet.apps.fun.gmusicbrowser.enable = lib.mkEnableOption "gmusicbrowser music player";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink =
            { config, ... }:
            {
                imports = [ inputs.gmusicbrowser.homeManagerModules.gmusicbrowser ];

                programs.gmusicbrowser.enable = true;
                home = {
                    persistence."/Storage/Apps/Fun/Gmusicbrowser".directories = [ ".config/gmusicbrowser" ];
                    file.".config/autostart/org.gmusicbrowser.gmusicbrowser.desktop".source =
                        config.lib.file.mkOutOfStoreSymlink "/home/beatlink/.nix-profile/share/applications/gmusicbrowser.desktop";
                };
            };
    };
}
