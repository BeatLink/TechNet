# MCP Servers ########################################################################################################################################
#
# Every MCP server shared by Odin's coding agents, with the API tokens they send, rendered from sops into each client's user config.
#
# Hazard: a managed /etc/claude-code/managed-mcp.json makes Claude Code refuse --strict-mcp-config and --mcp-config, which breaks every Agent SDK app.
# The *-mcp-servers units rewrite mcpServers at boot and on every change, so servers added from a client CLI are dropped; add them here instead.
#
{
    config,
    lib,
    pkgs,
    ...
}:
let
    tokens = [
        "x_nix_mcp_token"
        "x_backups_mcp_token"
        "x_media_tracker_mcp_token"
        "x_budget_mcp_token"
        "trilium_mcp_token"
        "wikidata_mcp_token"
    ];
    bearer = token: { Authorization = "Bearer ${config.sops.placeholder.${token}}"; };

    # ProfessionalWiki's MediaWiki server, built from the lockfile in ./mediawiki rather than fetched by npx, so it can be patched.
    # Its mwn client sends maxlag=5 on every request, and Wikidata counts its query service's lag (often 10 s or more) against that, so even reads
    # fail for hours at a time. The patch drops maxlag from reads and raises it to 30 s for writes, which are the requests that carry a CSRF token;
    # every write is approved by hand, so they are never the high-volume traffic maxlag exists to slow down.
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
        x-media-tracker = {
            url = "https://media-tracker.heimdall.technet/api/mcp";
            headers = bearer "x_media_tracker_mcp_token";
        };
        x-budget = {
            url = "https://budget.heimdall.technet/api/mcp";
            headers = bearer "x_budget_mcp_token";
        };
        x-dev.url = "http://127.0.0.1:3921/mcp";
        # Served by Heimdall, so the desktop apps need not be open; X-Tasks has a token of its own, apart from CODEX's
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
        # FoxMCP drives the running Firefox through its add-on, installed below. --single-instance makes every session join one shared worker
        # holding the add-on's WebSocket on port 8765, instead of each session fighting for the port. uv's own Python builds do not run on NixOS.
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
        # The MediaWiki server reads its wikis and their tokens from a config file, rendered from sops below.
        mediawiki = {
            type = "stdio";
            command = "${pkgs.nodejs}/bin/node";
            args = [ "${mediawikiModules}/node_modules/@professional-wiki/mediawiki-mcp-server/dist/index.js" ];
            env.CONFIG = config.sops.templates."mediawiki-mcp.json".path;
        };
    };
in
{
    options.technet.mcp.clients = lib.mkOption {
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
                };
            }
        );
        default = { };
        description = "MCP client configs whose mcpServers key is populated from the shared server list.";
    };

    config = {
        technet.mcp.clients.claude = {
            mount = "/home/beatlink/.claude";
            configPath = "/home/beatlink/.claude/.claude.json";
        };

        sops.secrets =
            builtins.listToAttrs (
                map (token: {
                    name = token;
                    value.sopsFile = "${config.technet.secrets.path}/claude-mcp.yaml";
                }) tokens
            )
            // {
                # Saved by scripts/set-codex-api-key.sh beside CODEX's keys; Claude Code's own, not CODEX's
                x_tasks_mcp_token.sopsFile = "${config.technet.secrets.path}/codex.yaml";
            };

        sops.templates =
            lib.mapAttrs' (
                name: client:
                lib.nameValuePair "${name}-mcp-servers.json" {
                    owner = "beatlink";
                    restartUnits = [ "${name}-mcp-servers.service" ];
                    content = builtins.toJSON {
                        mcpServers = builtins.mapAttrs (
                            _: server:
                            if client.stripType then builtins.removeAttrs server [ "type" ] else { type = "http"; } // server
                        ) servers;
                    };
                }
            ) config.technet.mcp.clients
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

        sops.templates =
            lib.mapAttrs' (
                name: client:
                lib.nameValuePair "${name}-mcp-servers.json" {
                    owner = "beatlink";
                    restartUnits = [ "${name}-mcp-servers.service" ];
                    content = builtins.toJSON {
                        mcpServers = builtins.mapAttrs (
                            _: server:
                            if client.stripType then builtins.removeAttrs server [ "type" ] else { type = "http"; } // server
                        ) servers;
                    };
                }
            ) config.technet.mcp.clients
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

        # The add-on half of FoxMCP. Firefox updates it from AMO; keep the server pin above on a version whose protocol matches.
        programs.firefox.policies.ExtensionSettings."foxmcp@codemud.org" = {
            installation_mode = "normal_installed";
            install_url = "https://addons.mozilla.org/firefox/downloads/latest/foxmcp/latest.xpi";

            # Writes the rendered server list over mcpServers in each client's user config, leaving the rest of the file alone.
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
                    '';
                }
            ) config.technet.mcp.clients;

            # Writes the rendered server list over mcpServers in each client's user config, leaving the rest of the file alone.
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
                    '';
                }
            ) config.technet.mcp.clients;

            environment.systemPackages = [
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
        # A symlink makes Claude Code watch /nix/store and balloon to gigabytes on every store change (anthropics/claude-code#98701).
        environment.etc."claude-code/managed-settings.json".mode = "0444";

        environment.systemPackages = [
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
