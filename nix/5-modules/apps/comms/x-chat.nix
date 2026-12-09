# X-Chat Desktop #####################################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.comms.xChat;
    x-chat = inputs.x-chat.packages.${pkgs.stdenv.hostPlatform.system}.desktop;
in
{
    options.technet.apps.comms.xChat.enable = lib.mkEnableOption "X-Chat desktop app";

    config = lib.mkIf cfg.enable {
        technet.desktop.apps.x-chat = {
            description = "X-Chat";
            command = "${x-chat}/bin/x-chat-desktop";
            desktopFile = "${x-chat}/share/applications/x-chat.desktop";
            socket = "$HOME/.config/x-chat/SingletonSocket";
        };

        home-manager.users.beatlink.home = {
            packages = [ x-chat ];
            persistence."/Storage/Apps/Comms/X-Chat".directories = [ ".config/x-chat" ];
        };
    };
}
