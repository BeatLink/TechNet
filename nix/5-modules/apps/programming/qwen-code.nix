# Qwen Code ##########################################################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.programming.qwenCode;
in
{
    options.technet.apps.programming.qwenCode.enable =
        lib.mkEnableOption "Qwen Code CLI and VSCodium companion extension";

    config = lib.mkIf cfg.enable {
        technet.apps.programming.mcpRemoval.files = [ "/home/beatlink/.qwen/settings.json" ];

        home-manager.users.beatlink = {
            home = {
                packages = [ pkgs.qwen-code ];
                persistence."/Storage/Apps/Programming/QwenCode".directories = [ ".qwen" ];
            };

            programs.vscodium.profiles.default.extensions =
                lib.mkIf config.technet.apps.programming.vscodium.enable
                    [ pkgs.nix-vscode-extensions.open-vsx.qwenlm.qwen-code-vscode-ide-companion ];
        };
    };
}
