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
    imports = [ inputs.x-chat.nixosModules.default ];

    options.technet.apps.comms.xChat.enable = lib.mkEnableOption "X-Chat desktop app";

    config = lib.mkIf cfg.enable {
        technet.desktop.apps.x-chat = {
            description = "X-Chat";
            command = "/run/current-system/sw/bin/x-chat-desktop";
            desktopFile = "${x-chat}/share/applications/x-chat.desktop";
            socket = "$HOME/.config/x-chat/SingletonSocket";
        };

        # X-App's programs.x-chat installs the app set to sync on its port (23926) and opens it on TCP and UDP, with mDNS
        programs.x-chat = {
            enable = true;
            openFirewall = true;
        };

        home-manager.users.beatlink.home = {
            persistence."/Storage/Apps/Comms/X-Chat".directories = [ ".config/x-chat" ];
        };
    };
}
