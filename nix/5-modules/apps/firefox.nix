# Firefox
#
# The browser, with the PWA and KeePassXC native messaging hosts, and its profile persisted under /Storage/Apps/Core/Firefox.
# Thor reaches Firefox over waypipe instead of installing its own, and what that needs is declared on Heimdall, which runs it.
#
{
    config,
    lib,
    pkgs,
    ...
}:
{
    options.technet.apps.firefox.enable = lib.mkEnableOption "Firefox";

    config = lib.mkIf config.technet.apps.firefox.enable {
        programs.firefox = {
            enable = true;
            nativeMessagingHosts.packages = with pkgs; [
                firefoxpwa
                keepassxc
            ];
        };

        home-manager.users.beatlink = {
            home = {
                persistence."/Storage/Apps/Core/Firefox" = {
                    directories = [
                        ".cache/mozilla/firefox"
                        ".config/mozilla/firefox"
                        ".local/share/mozilla/firefox"
                    ];
                };
            };
        };
    };
}
