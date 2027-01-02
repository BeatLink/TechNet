# VSCodium ###########################################################################################################################################
#
# The editor, its settings and its extension set. Two instances read this: Odin's own, and the one Heimdall runs for Thor over waypipe. Both are
# declared here rather than beside either host, because two copies of an editor's configuration drift apart.
#
# settings.json is a symlink into the store, so nothing set from the settings UI survives -- everything wanted has to be here. What follows was
# reconciled against settings.json.hmbackup, the mutable file home-manager displaced when it took the path over.
#
# The package itself is left to whoever enables this. Odin takes it from home-manager below; Heimdall also puts it on the system PATH, because a
# non-login ssh session is where its launches arrive.
#
{
    config,
    lib,
    inputs,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.programming.vscodium;
in
{
    options.technet.apps.programming.vscodium = {
        enable = lib.mkEnableOption "the shared VSCodium configuration";

        workstation.enable = lib.mkEnableOption "workstation dev toolchains, Claude Code, URL handlers, and persistence for VSCodium";

        claudeCode.enable =
            lib.mkEnableOption "Claude Code on this host itself, in the editor and as a command"
            // {
                default = true;
            };

        userSettings = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            description = "Editor settings shared by every VSCodium instance in the TechNet, written as a profile's userSettings.";
        };

        extensions = lib.mkOption {
            type = lib.types.listOf lib.types.package;
            default = [ ];
            description = "Base VSCodium extensions shared between the host editor and agent containers.";
        };

        claudeManagedSettings = lib.mkOption {
            type = (pkgs.formats.json { }).type;
            default = { };
            description = "Claude Code's managed settings, written to /etc/claude-code/managed-settings.json. Any module may add to them.";
        };

        claudeChecks = lib.mkOption {
            type = (pkgs.formats.json { }).type;
            internal = true;
            description = "The checks that every Claude Code in the TechNet runs, as the part of its managed settings that the host and the containers share.";
        };
    };

    config = lib.mkMerge [
        # Settings -----------------------------------------------------------------------------------------------------------------------------------
        {
            technet.apps.programming.vscodium.userSettings = {
                # Appearance -------------------------------------------------------------------------------------------------------------------------
                # With autoDetectColorScheme on, workbench.colorTheme
                # is ignored entirely -- the preferred* pair is what
                # applies, picked by the system light/dark preference.
                # colorTheme stays declared as the fallback for when
                # auto-detection is turned off.
                "window.autoDetectColorScheme" = true;
                "workbench.preferredLightColorTheme" = "Halon Light";
                "workbench.preferredDarkColorTheme" = "Halon Dark";
                "workbench.colorTheme" = "Halon Light";
                "workbench.tree.indent" = 20;
                "workbench.enableExperiments" = false;
                "workbench.editor.enablePreview" = false;
                "workbench.editor.showTabIndex" = true;
                "workbench.editorAssociations" = {
                    "*.nix" = "default";
                    "*.svg" = "default";
                };
                "workbench.settings.applyToAllProfiles" = [ "git.requireGitUserConfig" ];
                "window.newWindowProfile" = "Default";
                "editor.minimap.enabled" = false;

                # Files and explorer -----------------------------------------------------------------------------------------------------------------
                "files.autoSave" = "afterDelay";
                "files.autoSaveDelay" = 1000;
                "files.exclude" = {
                    "**/__pycache__" = true;
                    "**/*.pyc" = true;
                    "**/*.pyo" = true;
                };
                # Recursive watcher (inotify) was crawling ~200k dirs in X-Tech-Laboratories, mostly node_modules, and grew past 2 GiB.
                "files.watcherExclude" = {
                    "**/.direnv/**" = true;
                    "**/result" = true;
                    "**/flake.lock" = true;
                    "**/.git/objects/**" = true;
                    "**/.git/subtree-cache/**" = true;
                    "**/node_modules/**" = true;
                    "**/target/**" = true;
                    "**/dist/**" = true;
                    "**/.venv/**" = true;
                    # .claude holds agent worktrees, each a full checkout. VSCodium held 108k inotify watches on Odin without this, and
                    # every watch pins its inode's ZFS metadata in RAM where the ARC cannot evict it.
                    "**/.claude/**" = true;
                    "**/Thor-SD-Card-*/**" = true;
                    "**/X-Data/**" = true;
                };
                "explorer.confirmDelete" = false;
                "explorer.confirmDragAndDrop" = false;
                "explorer.compactFolders" = false;
                "explorer.sortOrder" = "filesFirst";

                # Editor -----------------------------------------------------------------------------------------------------------------------------
                "editor.formatOnSave" = true;
                "diffEditor.ignoreTrimWhitespace" = false;
                "diffEditor.codeLens" = true;
                "emmet.includeLanguages" = {
                    "javascript" = "javascriptreact";
                };
                "http.systemCertificatesNode" = true;

                # Terminal ---------------------------------------------------------------------------------------------------------------------------
                # Only bash is declared; the zsh/fish/tmux/pwsh entries
                # the old file carried named shells this machine does
                # not install.
                "terminal.integrated.defaultProfile.linux" = "bash";
                "terminal.integrated.profiles.linux" = {
                    bash = {
                        path = "bash";
                        icon = "terminal-bash";
                        args = [ ];
                        env = {
                            TERM = "xterm-256color";
                        };
                    };
                };
                "terminal.integrated.initialHint" = false;

                # Git --------------------------------------------------------------------------------------------------------------------------------
                "git.path" = "${pkgs.git}/bin/git";
                "git.enableSmartCommit" = true;
                "git.confirmSync" = false;
                "git.autofetch" = true;
                "git.showPushSuccessNotification" = true;
                "git.requireGitUserConfig" = false;
                "git.terminalAuthentication" = false;
                "git.useEditorAsCommitInput" = false;
                "git.replaceTagsWhenPull" = true;
                "github.gitProtocol" = "ssh";
                "scm.defaultViewMode" = "tree";

                # Languages --------------------------------------------------------------------------------------------------------------------------
                "[python]" = {
                    "editor.defaultFormatter" = "ms-python.black-formatter";
                    "editor.formatOnSave" = true;
                    "diffEditor.ignoreTrimWhitespace" = false;
                };
                "[nix]" = {
                    "editor.tabSize" = 4;
                };
                "[dockercompose]" = {
                    "editor.insertSpaces" = true;
                    "editor.tabSize" = 2;
                    "editor.autoIndent" = "advanced";
                    "editor.defaultFormatter" = "redhat.vscode-yaml";
                };
                "[github-actions-workflow]" = {
                    "editor.defaultFormatter" = "redhat.vscode-yaml";
                };
                "[vala]" = {
                    "editor.tabSize" = 4;
                    "editor.insertSpaces" = true;
                };
                "javascript.format.semicolons" = "remove";
                "javascript.preferences.quoteStyle" = "double";
                "javascript.updateImportsOnFileMove.enabled" = "always";
                "typescript.updateImportsOnFileMove.enabled" = "always";

                # Python formatting ------------------------------------------------------------------------------------------------------------------
                "black-formatter.path" = [ "${pkgs.black}/bin/black" ];
                "black-formatter.showNotifications" = "always";
                "black-formatter.interpreter" = [ "${pkgs.python3}/bin/python3" ];

                # Python language server -------------------------------------------------------------------------------------------------------------
                # Without Pylance, ms-python falls back to its bundled Jedi, which the store build leaves out, so the server
                # crash-loops; basedpyright serves the language instead.
                "python.languageServer" = "None";

                # Nix language server ----------------------------------------------------------------------------------------------------------------
                # The old file pointed at ~/.nix-profile, which is not
                # what installs these -- they come from home.packages
                # below, so name the store paths directly.
                "nix.enableLanguageServer" = true;
                "nix.serverPath" = "${pkgs.nixd}/bin/nixd";
                "nix.serverSettings" = {
                    nixd.formatting.command = [
                        "${pkgs.nixfmt}/bin/nixfmt"
                        "--indent"
                        "4"
                    ];
                };
                "nix.showUnstableFeatures" = true;

                # Vala language server ---------------------------------------------------------------------------------------------------------------
                "vala.languageServerPath" = "${pkgs.vala-language-server}/bin/vala-language-server";
                "vala.debugMode" = false;
                "vala.failOnCriticals" = false;

                # Vala lint --------------------------------------------------------------------------------------------------------------------------
                "linter-vala.config" = {
                    name = "Vala-Lint";
                    enabled = true;
                    languages = [ "vala" ];
                    capabilities = [ ];
                    configFiles = [
                        "vala-lint.conf"
                        ".vala-lint.conf"
                    ];
                    command = [
                        "${pkgs.vala-lint}/bin/io.elementary.vala-lint"
                        "--print-end"
                        [
                            "$config"
                            "--config"
                            "$config"
                        ]
                        "$file"
                    ];
                    url = "https://github.com/vala-lang/vala-lint";
                };

                # sops -------------------------------------------------------------------------------------------------------------------------------
                "sops.creationEnabled" = true;

                # todo-tree --------------------------------------------------------------------------------------------------------------------------
                "todo-tree.tree.showScanModeButton" = false;
                "todo-tree.general.tags" = [
                    "BUG"
                    "HACK"
                    "FIXME"
                    "TODO"
                    "XXX"
                    "[ ]"
                    "[x]"
                ];
                "todo-tree.regex.regex" = "(//|#|<!--|;|/\\*|^|^\\s*(-|\\d+.))\\s*($TAGS)";

                # Other extensions -------------------------------------------------------------------------------------------------------------------
                "claudeCode.preferredLocation" = "panel";
                "claudeCode.hideOnboarding" = true;
                "claudeCode.focusView" = true;
                # 0 means never; the sidebar otherwise hides sessions idle for 14 days.
                "claudeCode.archiveInactiveSessions" = 0;
                "chat.disableAIFeatures" = false;
                "chat.extensionUnification.enabled" = false;
                "liveServer.settings.donotShowInfoMsg" = true;
                "vscode-office.openOutline" = true;
                "redhat.telemetry.enabled" = true;
                # Extensions come from the store and mutableExtensionsDir
                # is off, so there is nothing for an auto-update to do.
                # As of 1.125 this is a string enum ("on"/"off"), not a
                # boolean -- `false` fails validation and silently falls
                # back to the "on" default.
                "extensions.autoUpdate" = "off";
            };
        }

        # Editor -------------------------------------------------------------------------------------------------------------------------------------
        (lib.mkIf cfg.enable {
            # home-manager.useGlobalPkgs is enabled in nix/2-users/common.nix, so the extension overlay is applied to the system package set rather than
            # a per-user one. allowUnfree is set by technet.system.packages.unfree in nix/5-modules/system/packages.nix, which covers the unfree
            # extensions here.
            nixpkgs.overlays = [
                inputs.nix-vscode-extensions.overlays.default
                # TEMPORARY: poetry rejects findpython 0.9; remove once nixos-unstable has NixOS/nixpkgs#607300.
                (_: prev: {
                    poetry = prev.poetry.overridePythonAttrs (old: {
                        pythonRelaxDeps = old.pythonRelaxDeps ++ [ "findpython" ];
                    });
                })
            ];

            technet.apps.programming.vscodium.extensions =
                with pkgs.nix-vscode-extensions.open-vsx;
                [
                    hediet.vscode-drawio
                    ms-python.python
                    ms-python.black-formatter
                    detachhead.basedpyright
                    brainytech.pycacheclear
                    signageos.signageos-vscode-sops
                    editorconfig.editorconfig
                    usernamehw.errorlens
                    tobermory.es6-string-html
                    dbaeumer.vscode-eslint
                    lokalise.i18n-ally
                    ms-vscode.live-server
                    jnoortheen.nix-ide
                    prince781.vala
                    tyriar.sort-lines
                    hex-ci.stylelint-plus
                    gruntfuggly.todo-tree
                    redhat.vscode-yaml
                    yzhang.markdown-all-in-one
                    cweijan.vscode-office
                    ms-playwright.playwright
                    tomoki1207.pdf
                    vivaxy.vscode-conventional-commits
                    jackiotyu.git-worktree-manager
                ]
                ++ (with pkgs.nix-vscode-extensions.vscode-marketplace; [
                    github.copilot
                    github.copilot-chat
                    fnando.linter
                    colinkiama.linter-vala
                    emeraldwalk.runonsave
                ])
                ++ [
                    inputs.halon.packages.${pkgs.stdenv.hostPlatform.system}.halon-vscode-theme
                ];

            home-manager.users.beatlink =
                { pkgs, ... }:
                {
                    programs.vscodium = {
                        enable = true;
                        mutableExtensionsDir = false;
                        profiles.default = {
                            enableExtensionUpdateCheck = true;
                            inherit (cfg) userSettings;
                            extensions =
                                cfg.extensions
                                ++ lib.optionals cfg.claudeCode.enable [
                                    pkgs.nix-vscode-extensions.open-vsx.anthropic.claude-code
                                    # Draws the vscode-llm-manager Claude Code plugin's pane as a view in the right-hand sidebar.
                                    inputs.vscode-llm-manager.packages.${pkgs.stdenv.hostPlatform.system}.vscode-extension
                                ];
                        };
                    };
                };
        })

        # Claude Code Managed Settings ---------------------------------------------------------------------------------------------------------------
        (lib.mkIf (cfg.claudeManagedSettings != { }) {
            environment.etc."claude-code/managed-settings.json" = {
                text = builtins.toJSON cfg.claudeManagedSettings;
                # A symlink makes Claude Code watch /nix/store and balloon to gigabytes on every store change (anthropics/claude-code#98701).
                mode = "0444";
            };
        })

        # Claude Code Checks -------------------------------------------------------------------------------------------------------------------------
        {
            technet.apps.programming.vscodium.claudeChecks =
                let
                    # The limits are the constants at the top of the script
                    run_checks = {
                        type = "command";
                        command = "${pkgs.python3}/bin/python3 -I ${./claude_checks.py}";
                        timeout = 10;
                    };
                in
                {
                    hooks = {
                        # Counts what the session changes, warns of a file too big and of the first edit in another repository, and says stop and think after
                        # many tool calls
                        PostToolUse = [ { hooks = [ run_checks ]; } ];
                        # Starts the count of tool calls again
                        UserPromptSubmit = [ { hooks = [ run_checks ]; } ];
                        # Refuses private words, edits in a shared main checkout, secrets on the terminal, Nix builds without a dry run and waiting by sleep;
                        # asks before a new CI workflow file and before work is thrown away; warns of background heavy jobs and full test suites
                        PreToolUse = [
                            {
                                matcher = "Write|Edit|MultiEdit|NotebookEdit|Bash";
                                hooks = [ run_checks ];
                            }
                        ];
                        # Blocks a stop once for a change too big, tests that outweigh the code, work not landed, a reply without the owner's format or
                        # evidence, and a worktree or branch left behind
                        Stop = [ { hooks = [ run_checks ]; } ];
                    };

                    permissions = {
                        # Asks before an issue is filed
                        ask = [
                            "Bash(gh issue create)"
                            "Bash(gh issue create *)"
                        ];
                        # Refuses plain force pushes, Claude Code started by Claude Code, and processes picked by their command line
                        deny = [
                            "Bash(git push --force)"
                            "Bash(git push --force *)"
                            "Bash(git push * --force)"
                            "Bash(git push * --force *)"
                            "Bash(git push -f)"
                            "Bash(git push -f *)"
                            "Bash(git push * -f)"
                            "Bash(git push * -f *)"
                            "Bash(claude -p *)"
                            "Bash(claude --print *)"
                            "Bash(claude * -p *)"
                            "Bash(claude * --print *)"
                            "Bash(pkill -f *)"
                            "Bash(pkill * -f *)"
                            "Bash(pgrep -f *)"
                            "Bash(pgrep * -f *)"
                        ];
                    };
                };

            technet.apps.programming.vscodium.claudeManagedSettings = lib.mkIf (
                cfg.enable && cfg.workstation.enable && cfg.claudeCode.enable
            ) cfg.claudeChecks;
        }

        # Workstation Toolchains & Claude Code -------------------------------------------------------------------------------------------------------
        (lib.mkIf (cfg.enable && cfg.workstation.enable) {
            # The conversation pane's Claude Code plugin, from the same repository as its VSCodium extension above.
            technet.apps.programming.vscodium.claudeManagedSettings = lib.mkIf cfg.claudeCode.enable {
                extraKnownMarketplaces.vscode-llm-manager.source = {
                    source = "github";
                    repo = "BeatLink/vscode-llm-manager";
                };
                enabledPlugins."vscode-llm-manager@vscode-llm-manager" = true;

                # Claude Code loads no MCP server from any source; the conversation pane's own tool is named in case the list is applied to it.
                allowManagedMcpServersOnly = true;
                allowedMcpServers = [ { serverName = "vscode-llm-manager"; } ];
                # For a session that was open when its servers were removed; "mcp__*" would block the pane, and "mcp__trilium" Trilium's own chat.
                permissions.deny = map (server: "mcp__${server}") [
                    "X-Tasks"
                    "foxmcp"
                    "mediawiki"
                    "npm"
                    "x-backups"
                    "x-books"
                    "x-budget"
                    "x-dev"
                    "x-fitness"
                    "x-games"
                    "x-movies"
                    "x-nix"
                ];
            };

            technet.apps.programming.mcpRemoval.files = lib.mkIf cfg.claudeCode.enable [
                "/home/beatlink/.claude/.claude.json"
            ];

            home-manager.users.beatlink =
                { config, pkgs, ... }:
                {
                    programs.claude-code.enable = cfg.claudeCode.enable;

                    xdg.desktopEntries = {
                        codium-vscode-url-handler = {
                            name = "VSCodium - vscode:// URL Handler";
                            exec = "codium --open-url %U";
                            type = "Application";
                            noDisplay = true;
                            mimeType = [ "x-scheme-handler/vscode" ];
                        };

                        claude-cli-url-handler = lib.mkIf cfg.claudeCode.enable {
                            name = "Claude Code - claude-cli:// URL Handler";
                            exec = "claude --handle-uri %u";
                            type = "Application";
                            noDisplay = true;
                            mimeType = [ "x-scheme-handler/claude-cli" ];
                        };
                    };

                    home = {
                        sessionVariables = lib.mkIf cfg.claudeCode.enable {
                            CLAUDE_CODE_TMPDIR = "${config.home.homeDirectory}/.claude/tmp";
                            CLAUDE_CONFIG_DIR = "${config.home.homeDirectory}/.claude";
                        };

                        packages = with pkgs; [
                            nixd
                            nixfmt
                            nil
                            vala
                            vala-language-server
                            vala-lint
                            meson
                            ninja
                            pkg-config
                            python3
                            black
                            poetry
                        ];

                        persistence."/Storage/Apps/Programming/VsCodium".directories = [
                            ".config/VSCodium"
                            ".local/share/codium"
                            ".vscode-oss"
                            ".vscode-oss-shared"
                            # the vscode-llm-manager plugin's trash of deleted conversations
                            ".local/share/vscode-llm-manager"
                        ]
                        ++ lib.optional cfg.claudeCode.enable ".claude";
                    };
                };
        })
    ];
}
