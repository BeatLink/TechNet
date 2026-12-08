# NewsFlash ##########################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.fun.newsflash;
in
{
    options.technet.apps.fun.newsflash.enable = lib.mkEnableOption "NewsFlash RSS feed reader";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home = {
            packages = [ pkgs.newsflash ];
            persistence."/Storage/Apps/Fun/NewsFlash".directories = [
                ".cache/news_flash"
                ".config/news-flash"
                ".local/share/news_flash"
                ".local/share/news-flash"
            ];
        };
    };
}
