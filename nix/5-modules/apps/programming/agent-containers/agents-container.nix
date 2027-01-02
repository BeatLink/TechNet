# Combined Coding Agents Container ###################################################################################################################
#
# Runs VSCodium (with Claude Code + conversation pane + all host extensions) and Antigravity IDE inside one isolated container, with a bottom Waybar
# dock providing launchers for each IDE and a clickable taskbar to switch between open windows.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.programming.agentContainers.agents;
    home = config.users.users.beatlink.home;
    rules_folder = "/Storage/Files/13-Tech/TechNet/claude-rules";
    system = pkgs.stdenv.hostPlatform.system;

    editor = pkgs.vscode-with-extensions.override {
        vscode = pkgs.vscodium;
        vscodeExtensions = config.technet.apps.programming.vscodium.extensions ++ [
            pkgs.nix-vscode-extensions.open-vsx.anthropic.claude-code
            inputs.vscode-llm-manager.packages.${system}.vscode-extension
        ];
    };

    editor_settings = pkgs.writers.writeJSON "vscodium-settings.json" (
        # The wrapper puts each session in a memory group of this host's desktop, which the container does not have
        removeAttrs config.technet.apps.programming.vscodium.userSettings [
            "claudeCode.claudeProcessWrapper"
        ]
    );

    managed_settings = config.technet.apps.programming.vscodium.claudeChecks // {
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

    launch_claude = pkgs.writeShellScript "launch-claude" ''
        setsid -f codium --password-store=basic >/dev/null 2>&1
    '';

    launch_antigravity = pkgs.writeShellScript "launch-antigravity" ''
        setsid -f antigravity-ide --password-store=basic >/dev/null 2>&1
    '';

    waybar_config = pkgs.writers.writeJSON "agent-dock-config.json" {
        layer = "top";
        position = "bottom";
        height = 36;
        spacing = 6;
        modules-left = [
            "custom/claude"
            "custom/antigravity"
        ];
        modules-center = [ "wlr/taskbar" ];
        "custom/claude" = {
            format = " + Claude ";
            tooltip-format = "Launch VSCodium (Claude Code)";
            on-click = "${launch_claude}";
        };
        "custom/antigravity" = {
            format = " + Antigravity ";
            tooltip-format = "Launch Antigravity IDE";
            on-click = "${launch_antigravity}";
        };
        "wlr/taskbar" = {
            format = "{icon} {title:.28}";
            icon-size = 18;
            tooltip-format = "{title}";
            on-click = "activate";
            on-click-middle = "close";
        };
    };

    waybar_style = pkgs.writeText "agent-dock-style.css" ''
        * {
            font-family: sans-serif;
            font-size: 13px;
            border: none;
            border-radius: 0;
        }
        window#waybar {
            background: #1a1b26;
            color: #c0caf5;
            border-top: 1px solid #2f334d;
        }
        #custom-claude,
        #custom-antigravity {
            background: #292e42;
            color: #c0caf5;
            padding: 0 12px;
            margin: 4px 2px;
            border-radius: 6px;
            font-weight: 600;
        }
        #custom-claude:hover,
        #custom-antigravity:hover {
            background: #3d59a1;
            color: #ffffff;
        }
        #taskbar button {
            background: #24283b;
            color: #a9b1d6;
            padding: 0 10px;
            margin: 4px 2px;
            border-radius: 6px;
        }
        #taskbar button.active {
            background: #3d59a1;
            color: #ffffff;
            font-weight: 600;
        }
        #taskbar button:hover {
            background: #343b58;
            color: #ffffff;
        }
    '';
in
{
    config = lib.mkMerge [
        {
            technet.apps.programming.agentContainers.agents = {
                label = "Coding Agents";
                icon = "vscodium";
                persistenceRoot = "/Storage/Apps/Programming/AgentContainer";
                address = "10.233.3.2";
                hostAddress = "10.233.3.1";
                memoryHigh = "12G";
                memoryMax = "16G";

                packages = [
                    editor
                    pkgs.claude-code
                    pkgs.antigravity-ide
                    pkgs.waybar
                    pkgs.util-linux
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
                    ${pkgs.python3}/bin/python3 -I ${../mcp-removal/remove_mcp_servers.py} ~/.gemini/config/mcp_config.json || true
                '';
                # Waybar stays in the foreground as the session dock/taskbar so closing one IDE does not stop the other; closing the outer window exits labwc and powers off the container.
                command = "waybar -c ${waybar_config} -s ${waybar_style}";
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
                    message = "The agents container takes its editor extensions and claude-code from the vscodium and claude modules.";
                }
            ];
        })

        (lib.mkIf (cfg.enable && cfg.removeFromHost) {
            technet.apps.programming.vscodium.claudeCode.enable = false;
            technet.apps.programming.antigravity.enable = lib.mkForce false;
        })
    ];
}
