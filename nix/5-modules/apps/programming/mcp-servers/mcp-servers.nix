# MCP Servers ########################################################################################################################################
#
# Every MCP server shared by Odin's coding agents, with the API tokens they send, rendered from sops into each client's user config.
# No server is on by default. Antigravity lists them all as disabled, and Claude Code lists them all in /mcp, switched off in each project the
# first time a session starts there; switch one on in /mcp. `claude-mcp <server>... [-- claude args]` still starts a session with only those.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.mcp;

    tokens = [
        "x_nix_mcp_token"
        "x_backups_mcp_token"
        "x_media_tracker_mcp_token"
        "x_budget_mcp_token"
        "trilium_mcp_token"
        "wikidata_mcp_token"
    ];
    bearer = token: { Authorization = "Bearer ${config.sops.placeholder.${token}}"; };

    mediawikiModules = pkgs.importNpmLock.buildNodeModules {
        npmRoot = ./mediawiki;
        inherit (pkgs) nodejs;
        derivationArgs.postInstall = ''
            substituteInPlace $out/node_modules/@professional-wiki/mediawiki-mcp-server/dist/wikis/mwnProvider.js \
                --replace-fail "const instance = this.createMwn(options);" \
                    "const instance = this.createMwn(options); const request = instance.request.bind(instance); instance.request = (params, opts) => request({ maxlag: params.token ? 30 : undefined, ...params }, opts);"
        '';
    };

    servers = {
        x-nix = {
            url = "https://nix.heimdall.technet/api/mcp";
            headers = bearer "x_nix_mcp_token";
        };
        x-backups = {
            url = "https://backups.heimdall.technet/api/mcp";
            headers = bearer "x_backups_mcp_token";
        };
        x-movies = {
            url = "https://movies.heimdall.technet/api/mcp";
            headers = bearer "x_media_tracker_mcp_token";
        };
        x-budget = {
            url = "https://budget.heimdall.technet/api/mcp";
            headers = bearer "x_budget_mcp_token";
        };
        x-dev.url = "http://127.0.0.1:3921/mcp";
        x-fitness = {
            url = "https://fitness.heimdall.technet/api/mcp";
            headers = bearer "x_fitness_mcp_token";
        };
        X-Tasks = {
            url = "https://tasks.heimdall.technet/api/mcp";
            headers = bearer "x_tasks_mcp_token";
        };
        trilium = {
            url = "http://127.0.0.1:37840/mcp";
            headers.Authorization = config.sops.placeholder.trilium_mcp_token;
        };
        npm = {
            type = "stdio";
            command = "${pkgs.nodejs}/bin/npx";
            args = [
                "-y"
                "@mikusnuz/npm-mcp@1.4.0"
            ];
        };
        foxmcp = {
            type = "stdio";
            command = "${pkgs.uv}/bin/uvx";
            args = [
                "--python"
                "${pkgs.python3}/bin/python3"
                "--from"
                "foxmcp==1.7.0"
                "foxmcp"
                "--stdio"
                "--single-instance"
            ];
            env.UV_PYTHON_DOWNLOADS = "never";
        };
        mediawiki = {
            type = "stdio";
            command = "${pkgs.nodejs}/bin/node";
            args = [
                "${mediawikiModules}/node_modules/@professional-wiki/mediawiki-mcp-server/dist/index.js"
            ];
            env.CONFIG = config.sops.templates."mediawiki-mcp.json".path;
        };
    };

    render =
        client: server:
        (if client.stripType then builtins.removeAttrs server [ "type" ] else { type = "http"; } // server)
        // lib.optionalAttrs (client.mode == "disabled") { disabled = true; };

    # One config file per server for Claude Code, so a session loads only the ones named on its command line
    claudeServerTemplates = lib.mapAttrs' (
        name: server:
        lib.nameValuePair "claude-mcp-${name}.json" {
            owner = "beatlink";
            content = builtins.toJSON { mcpServers.${name} = { type = "http"; } // server; };
        }
    ) servers;

    # Adds every server to disabledMcpServers in each project not yet seen: the hook's cwd, or with --existing every project in the config
    mcp-default-off = pkgs.writeShellApplication {
        name = "mcp-default-off";
        runtimeInputs = [
            pkgs.coreutils
            pkgs.gnugrep
            pkgs.jq
        ];
        text = ''
            config=${lib.escapeShellArg cfg.clients.claude.configPath}
            seen="$(dirname "$config")/mcp-default-off.seen"
            [ -s "$config" ] || exit 0
            touch "$seen"

            if [ "''${1:-}" = "--existing" ]; then
                mapfile -t dirs < <(jq -r '.projects // {} | keys[]' "$config")
            else
                dirs=("$(jq -r '.cwd // empty')")
            fi

            new=()
            for dir in "''${dirs[@]}"; do
                if [ -n "$dir" ] && ! grep -Fxq -- "$dir" "$seen"; then
                    new+=("$dir")
                fi
            done
            [ ''${#new[@]} -gt 0 ] || exit 0

            next=$(mktemp "$config.XXXXXX")
            jq --argjson servers ${lib.escapeShellArg (builtins.toJSON (builtins.attrNames servers))} '
                reduce $ARGS.positional[] as $dir (.;
                    .projects[$dir].disabledMcpServers = ((.projects[$dir].disabledMcpServers // []) + $servers | unique))
            ' "$config" --args "''${new[@]}" > "$next"
            mv "$next" "$config"
            printf '%s\n' "''${new[@]}" >> "$seen"
        '';
    };

    claude-mcp = pkgs.writeShellApplication {
        name = "claude-mcp";
        text = ''
            declare -A configs=(
            ${lib.concatStringsSep "\n" (
                lib.mapAttrsToList (
                    name: _: "    [${name}]=${config.sops.templates."claude-mcp-${name}.json".path}"
                ) servers
            )}
            )

            if [ $# -eq 0 ] || [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
                echo "usage: claude-mcp <server>... [-- claude args]" >&2
                echo "servers: ''${!configs[*]}" >&2
                exit 1
            fi

            paths=()
            while [ $# -gt 0 ] && [ "$1" != "--" ]; do
                if [ -z "''${configs[$1]:-}" ]; then
                    echo "claude-mcp: unknown server '$1' (servers: ''${!configs[*]})" >&2
                    exit 1
                fi
                paths+=("''${configs[$1]}")
                shift
            done
            if [ "''${1:-}" = "--" ]; then
                shift
            fi

            if [ ''${#paths[@]} -eq 0 ]; then
                echo "claude-mcp: specify at least one server" >&2
                exit 1
            fi

            # --mcp-config takes every path after it, so it goes last to keep it from swallowing a prompt
            exec claude "$@" --mcp-config "''${paths[@]}"
        '';
    };
in
{
    options.technet.mcp = {
        enable = lib.mkEnableOption "shared MCP server configurations for coding agents";

        clients = lib.mkOption {
            type = lib.types.attrsOf (
                lib.types.submodule {
                    options = {
                        mount = lib.mkOption {
                            type = lib.types.str;
                            description = "Persisted mount path required before writing the MCP config.";
                        };
                        configPath = lib.mkOption {
                            type = lib.types.str;
                            description = "Target JSON file whose mcpServers key is managed.";
                        };
                        stripType = lib.mkOption {
                            type = lib.types.bool;
                            default = false;
                            description = "Whether to drop the transport type field instead of defaulting HTTP servers to http.";
                        };
                        mode = lib.mkOption {
                            type = lib.types.enum [
                                "enabled"
                                "disabled"
                                "none"
                            ];
                            default = "disabled";
                            description = "Write every server as enabled, write them all with disabled = true, or write an empty list (servers then come per session).";
                        };
                    };
                }
            );
            default = { };
            description = "MCP client configs whose mcpServers key is populated from the shared server list.";
        };
    };

    config = lib.mkIf cfg.enable {
        technet.mcp.clients.claude = {
            mount = "/home/beatlink/.claude";
            configPath = "/home/beatlink/.claude/.claude.json";
            mode = "enabled";
        };

        sops.secrets =
            builtins.listToAttrs (
                map (token: {
                    name = token;
                    value.sopsFile = "${config.technet.security.sops.path}/claude-mcp.yaml";
                }) tokens
            )
            // {
                x_tasks_mcp_token.sopsFile = "${config.technet.security.sops.path}/codex.yaml";
            };

        sops.templates =
            lib.mapAttrs' (
                name: client:
                lib.nameValuePair "${name}-mcp-servers.json" {
                    owner = "beatlink";
                    restartUnits = [ "${name}-mcp-servers.service" ];
                    content = builtins.toJSON {
                        mcpServers = lib.optionalAttrs (client.mode != "none") (
                            builtins.mapAttrs (_: render client) servers
                        );
                    };
                }
            ) cfg.clients
            // claudeServerTemplates
            // {
                "mediawiki-mcp.json" = {
                    owner = "beatlink";
                    content = builtins.toJSON {
                        defaultWiki = "www.wikidata.org";
                        allowWikiManagement = false;
                        wikis."www.wikidata.org" = {
                            sitename = "Wikidata";
                            server = "https://www.wikidata.org";
                            articlepath = "/wiki";
                            scriptpath = "/w";
                            token = config.sops.placeholder.wikidata_mcp_token;
                        };
                    };
                };
            };

        programs.firefox.policies.ExtensionSettings."foxmcp@codemud.org" = {
            installation_mode = "normal_installed";
            install_url = "https://addons.mozilla.org/firefox/downloads/latest/foxmcp/latest.xpi";
        };

        systemd.services = lib.mapAttrs' (
            name: client:
            lib.nameValuePair "${name}-mcp-servers" {
                wantedBy = [ "multi-user.target" ];
                unitConfig.RequiresMountsFor = [ client.mount ];
                serviceConfig = {
                    Type = "oneshot";
                    RemainAfterExit = true;
                    User = "beatlink";
                    UMask = "0077";
                };
                path = [
                    pkgs.coreutils
                    pkgs.jq
                ];
                script = ''
                    config=${lib.escapeShellArg client.configPath}
                    mkdir -p "$(dirname "$config")"
                    [ -s "$config" ] || echo '{}' > "$config"
                    next=$(mktemp "$config.XXXXXX")
                    jq --slurpfile servers ${
                        config.sops.templates."${name}-mcp-servers.json".path
                    } '.mcpServers = $servers[0].mcpServers' "$config" > "$next"
                    mv "$next" "$config"
                ''
                + lib.optionalString (name == "claude") ''
                    ${lib.getExe mcp-default-off} --existing
                '';
            }
        ) cfg.clients;

        environment.etc."claude-code/managed-settings.json" = {
            text = builtins.toJSON {
                hooks.SessionStart = [
                    {
                        hooks = [
                            {
                                type = "command";
                                command = lib.getExe mcp-default-off;
                            }
                        ];
                    }
                ];
                permissions.ask = [
                    "mcp__npm"
                ]
                ++ map (tool: "mcp__mediawiki__${tool}") [
                    "add-wiki"
                    "create-page"
                    "delete-page"
                    "move-page"
                    "neowiki-create-subject"
                    "neowiki-delete-subject"
                    "neowiki-set-main-subject"
                    "neowiki-update-subject"
                    "oauth-logout"
                    "protect-page"
                    "remove-wiki"
                    "undelete-page"
                    "update-file"
                    "update-file-from-url"
                    "update-page"
                    "upload-file"
                    "upload-file-from-url"
                    "wikibase-add-statement"
                    "wikibase-edit-entity"
                ];
            };
            # A symlink makes Claude Code watch /nix/store and balloon to gigabytes on every store change (anthropics/claude-code#98701).
            mode = "0444";
        };

        environment.systemPackages = [
            claude-mcp
            (pkgs.writeShellApplication {
                name = "set-mcp-token";
                runtimeInputs = [
                    pkgs.git
                    pkgs.python3
                    pkgs.sops
                ];
                text = ''exec python3 ${./set-mcp-token.py} "$@"'';
            })
        ];
    };
}
