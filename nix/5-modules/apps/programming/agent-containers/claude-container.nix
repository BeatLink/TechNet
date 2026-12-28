# Claude Code's Container ############################################################################################################################
#
# An editor of its own with Claude Code and the conversation pane. It starts with an empty home: the owner's rule files are there to read, and
# neither history nor sign-in is copied from this host.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.programming.agentContainers.claude;
    home = config.users.users.beatlink.home;
    rules_folder = "/Storage/Apps/Programming/VsCodium/home/beatlink/.claude";
    system = pkgs.stdenv.hostPlatform.system;

    editor = pkgs.vscode-with-extensions.override {
        vscode = pkgs.vscodium;
        vscodeExtensions = [
            pkgs.nix-vscode-extensions.open-vsx.anthropic.claude-code
            pkgs.nix-vscode-extensions.open-vsx.jnoortheen.nix-ide
            inputs.halon.packages.${system}.halon-vscode-theme
            inputs.vscode-llm-manager.packages.${system}.vscode-extension
        ];
    };

    editor_settings = pkgs.writers.writeJSON "vscodium-settings.json" (
        # The wrapper puts each session in a memory group of this host's desktop, which the container does not have
        removeAttrs config.technet.apps.programming.vscodium.userSettings [
            "claudeCode.claudeProcessWrapper"
        ]
    );

    managed_settings = {
        extraKnownMarketplaces.vscode-llm-manager.source = {
            source = "github";
            repo = "BeatLink/vscode-llm-manager";
        };
        enabledPlugins."vscode-llm-manager@vscode-llm-manager" = true;

        # MCP servers come from plugins only; an allowlist can take away the conversation pane's tool, which Claude Code serves over MCP.
        strictPluginOnlyCustomization = [ "mcp" ];
        disableClaudeAiConnectors = true;

        env.CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC = "1";
    };
in
{
    config = lib.mkMerge [
        {
            technet.apps.programming.agentContainers.claude = {
                label = "Claude Code";
                icon = "vscodium";
                persistenceRoot = "/Storage/Apps/Programming/ClaudeContainer";
                address = "10.233.1.2";
                hostAddress = "10.233.1.1";
                memoryHigh = "8G";
                memoryMax = "10G";

                packages = [
                    editor
                    pkgs.claude-code
                ];
                environment = {
                    CLAUDE_CONFIG_DIR = "${home}/.claude";
                    CLAUDE_CODE_TMPDIR = "${home}/.claude/tmp";
                    # The managed settings set this for Claude Code itself; the VSCodium extension's own code looks for it in its environment.
                    CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC = "1";
                };
                beforeStart = ''
                    mkdir -p ~/.claude/tmp ~/.config/VSCodium/User
                    # A copy, since an extension that cannot write the settings leaves an unsaved tab and an error in every new window
                    install -m 0644 ${editor_settings} ~/.config/VSCodium/User/settings.json
                '';
                # --verbose waits for the Electron main process to exit; --wait uses a per-window marker file that deletes on Open Folder and powers off the container.
                command = "codium --verbose --password-store=basic";
                system.environment.etc."claude-code/managed-settings.json" = {
                    text = builtins.toJSON managed_settings;
                    # A symlink makes Claude Code watch /nix/store and balloon to gigabytes on every store change (anthropics/claude-code#98701).
                    mode = "0444";
                };

                readOnlyInHome =
                    map
                        (name: {
                            source = "${rules_folder}/${name}";
                            target = ".claude/${name}";
                        })
                        [
                            "CLAUDE.md"
                            "settings.json"
                            "agents"
                            "scripts"
                            "packs"
                            "sections"
                            "skills"
                            "commands"
                        ];
            };
        }

        (lib.mkIf cfg.enable {
            assertions = [
                {
                    assertion =
                        config.technet.apps.programming.vscodium.enable && config.technet.apps.programming.claude.enable;
                    message = "The claude container takes its editor extensions and claude-code from the vscodium and claude modules.";
                }
            ];
        })

        (lib.mkIf (cfg.enable && cfg.removeFromHost) {
            technet.apps.programming.vscodium.claudeCode.enable = false;
        })
    ];
}
