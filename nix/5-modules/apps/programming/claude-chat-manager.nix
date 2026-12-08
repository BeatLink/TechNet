# Claude Chat Manager ################################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.programming.claudeChatManager;
in
{
    options.technet.apps.programming.claudeChatManager.enable =
        lib.mkEnableOption "Claude Chat Manager CLI, GTK, and web UI";

    config = lib.mkIf cfg.enable {
        home-manager.users.beatlink.home = {
            packages = [ inputs.claude-chat-manager.packages.${pkgs.stdenv.hostPlatform.system}.default ];
            persistence."/Storage/Apps/Programming/ClaudeChatManager".directories = [
                ".config/claude-chat-manager"
                ".local/share/claude-chat-manager"
            ];
        };
    };
}
