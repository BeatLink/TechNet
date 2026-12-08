# Dev profile: coding editors, AI agents, MCP servers, toolchains, and commit signing

{ config, lib, ... }:
{
    options.technet.profiles.dev.enable = lib.mkEnableOption "the software development profile";

    config = lib.mkIf config.technet.profiles.dev.enable {
        technet = {
            mcp.enable = lib.mkDefault true;

            apps = {
                programming = {
                    antigravity.enable = lib.mkDefault true;
                    battletimeAppbuilder.enable = lib.mkDefault true;
                    claudeChatManager.enable = lib.mkDefault true;
                    claudeDesktop.enable = lib.mkDefault true;
                    gh.enable = lib.mkDefault true;
                    nodejs.enable = lib.mkDefault true;
                    sqlitebrowser.enable = lib.mkDefault true;
                    vscodium = {
                        enable = lib.mkDefault true;
                        workstation.enable = lib.mkDefault true;
                    };
                };

                tools.gitSigning.enable = lib.mkDefault true;
            };
        };
    };
}
