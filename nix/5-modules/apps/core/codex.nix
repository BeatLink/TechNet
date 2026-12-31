# CODEX ##############################################################################################################################################
#
# The contexts and assistant app built in /Storage/Files/13-Tech/X-Tech-Laboratories/CODEX, installed from its GitHub flake, plus its optional
# local llama-swap + PolyStrata + llama.cpp model router.
#

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.core.codex;

    secret = name: config.sops.secrets.${name}.path;

    mcpToken = {
        sopsFile = "${config.technet.security.sops.path}/claude-mcp.yaml";
        owner = "beatlink";
    };

    # scripts/set-codex-api-key.sh writes the engine keys here; a key is declared only once the file names it, since sops-nix fails on a missing one
    keysFile = "${config.technet.security.sops.path}/codex.yaml";
    hasKey =
        name:
        builtins.pathExists keysFile
        && lib.any (line: lib.hasPrefix "${name}:" line) (
            lib.splitString "\n" (builtins.readFile keysFile)
        );
    hasAnthropicKey = hasKey "anthropic_api_key";

    # A token made on X-Tasks' Your account for CODEX; until it is saved, the old shared token is used
    hasXTasksToken = hasKey "x_tasks_codex_token";

    # PolyStrata (https://github.com/simplexai-labs/PolyStrata, Apache 2.0): local inference server with an OpenAI-compatible API.
    polystrata =
        let
            version = "0.2.20-poly.12";

            source = pkgs.fetchFromGitHub {
                owner = "simplexai-labs";
                repo = "PolyStrata";
                rev = "v${version}";
                hash = "sha256-z+orfpfV8rhAaoS8mf6bCw3BXh4gMnIUd6FDa3VN8hY=";
            };

            engine = pkgs.stdenv.mkDerivation {
                pname = "strata-poly";
                inherit version;

                src = pkgs.fetchurl {
                    url = "https://github.com/simplexai-labs/PolyStrata/releases/download/v${version}/strata-poly-linux-x64-cuda13-7c16e2d38bef8f3b.tar.gz";
                    hash = "sha256-q1HSZ3wdUYJXp6tiRknRNwAo9elR+yfz2g7r06MYnnQ=";
                };

                sourceRoot = ".";

                nativeBuildInputs = [
                    pkgs.autoPatchelfHook
                    pkgs.autoAddDriverRunpath
                ];

                buildInputs = [
                    pkgs.stdenv.cc.cc.lib
                    pkgs.cudaPackages_13_0.cuda_cudart
                    pkgs.cudaPackages_13_0.libcublas
                ];

                # libcuda comes from the NVIDIA driver at run time, through the driver runpath
                autoPatchelfIgnoreMissingDeps = [ "libcuda.so.1" ];

                installPhase = ''
                    runHook preInstall
                    mkdir -p $out/bin
                    cp -a strata-poly strata-vision BUILD.json $out/bin/
                    runHook postInstall
                '';
            };

            python = pkgs.python3.withPackages (
                packages: with packages; [
                    numpy
                    jinja2
                    regex
                    pyyaml
                    requests
                    pillow
                    psutil
                    truststore
                ]
            );

            terminal = "${source}/terminal";

            serve = pkgs.writeShellScriptBin "polystrata-serve" ''
                export PYTHONDONTWRITEBYTECODE=1
                exec ${python}/bin/python ${terminal}/serve/server.py --engine strata --config "$1" --host 127.0.0.1 --port "$2"
            '';

            prepare = pkgs.writeShellScriptBin "polystrata-prepare" ''
                export PYTHONDONTWRITEBYTECODE=1
                exec ${python}/bin/python ${terminal}/tools/strata_tokenizer.py --gguf "$1" --out "$2"
            '';
        in
        pkgs.symlinkJoin {
            name = "polystrata-${version}";
            paths = [
                serve
                prepare
            ];
            passthru.engine = "${engine}/bin/strata-poly";
        };

    models = "/Storage/Files/13-Tech/X-Tech-Laboratories/CODEX/models";

    # Odin's dGPU is an 8.6 part, so one architecture keeps the CUDA build short
    llama = (pkgs.llama-cpp.override { cudaSupport = true; }).overrideAttrs (previous: {
        cmakeFlags = previous.cmakeFlags ++ [ "-DCMAKE_CUDA_ARCHITECTURES=86" ];
    });

    flock = "${pkgs.util-linux}/bin/flock /run/user/1000/codex-gpu.lock";
    chat_port = 18082;

    inkling_state = "/home/beatlink/.local/state/polystrata/inkling-2-mini-ud-q2_k_xl";
    inkling_model = "${models}/Inkling-2-Mini-UD-Q2_K_XL.gguf";

    inkling_config = pkgs.writeText "strata-inkling-2-mini.json" (
        builtins.toJSON {
            exe = polystrata.engine;
            args = [
                "--model"
                inkling_model
                "--max-context"
                "98304"
                "--expert-profile"
                "${inkling_state}/expert-profile.txt"
                "--attn-requant"
                "q5_k"
                "--loop-bf16"
                "--tail-skip"
                "4"
                "--kv"
                "fp8"
            ];
            cwd = inkling_state;
            tokenizer = "${inkling_state}/tokenizer";
            model_name = "inkling-2-mini";
            display_name = "Inkling 2 Mini UD-Q2_K_XL";
            log = "${inkling_state}/strata.log";
            port = chat_port;
            mtp = false;
            gpu = 0;
            reasoning_effort = "low";
        }
    );

    poly_run =
        name: model: state: cfgFile:
        pkgs.writeShellScript "polystrata-${name}-run" ''
            set -euo pipefail
            mkdir -p ${state}
            [ -e ${state}/tokenizer/vocab.json ] || ${polystrata}/bin/polystrata-prepare ${model} ${state}
            install -m 644 ${cfgFile} ${state}/strata.json
            exec ${flock} ${polystrata}/bin/polystrata-serve ${state}/strata.json "$1"
        '';

    inkling_run = poly_run "inkling" inkling_model inkling_state inkling_config;

    qwen4_state = "/home/beatlink/.local/state/polystrata/qwen4-35b-a3b-ud-iq3_xxs";
    qwen4_model = "${models}/Qwen4-35B-A3B-UD-IQ3_XXS-00001-of-00002.gguf";

    qwen4_config = pkgs.writeText "strata-qwen4-35b-a3b.json" (
        builtins.toJSON {
            exe = polystrata.engine;
            args = [
                "--model"
                qwen4_model
                "--max-context"
                "32768"
                "--expert-profile"
                "${qwen4_state}/expert-profile.txt"
                "--no-draft"
                "--basinkv"
                "--ple-direct"
                "--stage-ring"
                "1"
            ];
            cwd = qwen4_state;
            tokenizer = "${qwen4_state}/tokenizer";
            model_name = "qwen4-35b-a3b";
            display_name = "Qwen4-35B-A3B UD-IQ3_XXS";
            arch = "qwen4exp";
            log = "${qwen4_state}/strata.log";
            port = chat_port;
            mtp = false;
            gpu = 0;
        }
    );

    qwen4_run = poly_run "qwen4" qwen4_model qwen4_state qwen4_config;

    swap_config = (pkgs.formats.yaml { }).generate "codex-llama-swap.yaml" {
        healthCheckTimeout = 300;
        startPort = chat_port + 1;
        globalTTL = 900;
        unloadTimeout = 15;
        models = {
            "inkling-2-mini" = {
                cmd = "${inkling_run} \${PORT}";
                checkEndpoint = "/health";
            };
            "qwen4-35b-a3b" = {
                cmd = "${qwen4_run} \${PORT}";
                checkEndpoint = "/health";
            };
            # The Q2_0 file runs on stock llama.cpp from b11556 (https://huggingface.co/prism-ml/Ternary-Bonsai-2.5-27B-GGUF), with its card's sampling
            "ternary-bonsai-2.5-27b" = {
                cmd = "${flock} ${llama}/bin/llama-server --host 127.0.0.1 --port \${PORT} --model ${models}/Ternary-Bonsai-2.5-27B-Q2_0.gguf --alias ternary-bonsai-2.5-27b -fa on -ctk q8_0 -ctv q8_0 -c 32768 -t 6 -b 512 -ub 512 --parallel 1 --jinja --reasoning-format auto --temp 1.0 --top-p 0.95 --top-k 20 --min-p 0";
                checkEndpoint = "/health";
            };
        };
    };
in
{
    imports = [ inputs.codex.nixosModules.default ];

    options.technet.apps.core.codex = {
        enable = lib.mkEnableOption "CODEX desktop app and declared engine/source/MCP configuration";
        localModels.enable = lib.mkEnableOption "llama-swap local model router (PolyStrata + llama.cpp CUDA)";
    };

    config = lib.mkIf cfg.enable (
        lib.mkMerge [
            {
                sops.secrets = {
                    x_budget_mcp_token = mcpToken;
                    x_movies_mcp_token = mcpToken;
                    x_books_mcp_token = mcpToken;
                    x_games_mcp_token = mcpToken;

                    anthropic_api_key = lib.mkIf hasAnthropicKey {
                        sopsFile = keysFile;
                        owner = "beatlink";
                    };

                    x_tasks_codex_token = lib.mkIf hasXTasksToken {
                        sopsFile = keysFile;
                        owner = "beatlink";
                    };
                };

                programs.codex.declared = {
                    engines = {
                        # codex-llm (llama-swap) answers here, starting whichever model CODEX asks for on demand and unloading it when idle
                        "codex.openai" = {
                            endpoint = "http://127.0.0.1:${toString chat_port}/v1";
                            model = "inkling-2-mini";
                            context_size = 98304;
                            # Every tool described is about 92k tokens, nearly the whole context; the core set leaves room for the conversation
                            tool_set = "core";
                        };
                    }
                    // lib.optionalAttrs hasAnthropicKey {
                        "codex.anthropic".key_file = secret "anthropic_api_key";
                    };
                    engine = "openai";
                    sources = {
                        "codex.x-tasks" = {
                            address = "https://tasks.heimdall.technet";
                            token_file = secret (if hasXTasksToken then "x_tasks_codex_token" else "x_tasks_access_token");
                        };
                        "codex.trilium" = {
                            address = "https://trilium.heimdall.technet";
                            token_file = secret "trilium_etapi_token";
                        };
                    };
                    mcpServers = [
                        {
                            id = "x-fitness";
                            name = "X-Fitness";
                            address = "https://fitness.heimdall.technet/api/mcp";
                            tokenFile = secret "x_fitness_mcp_token";
                        }
                        {
                            id = "x-budget";
                            name = "X-Budget";
                            address = "https://budget.heimdall.technet/api/mcp";
                            tokenFile = secret "x_budget_mcp_token";
                        }
                        {
                            id = "x-movies";
                            name = "X-Movies";
                            address = "https://movies.heimdall.technet/api/mcp";
                            tokenFile = secret "x_movies_mcp_token";
                        }
                        {
                            id = "x-books";
                            name = "X-Books";
                            address = "https://books.heimdall.technet/api/mcp";
                            tokenFile = secret "x_books_mcp_token";
                        }
                        {
                            id = "x-games";
                            name = "X-Games";
                            address = "https://games.heimdall.technet/api/mcp";
                            tokenFile = secret "x_games_mcp_token";
                        }
                        {
                            id = "x-tasks";
                            name = "X-Tasks";
                            address = "https://tasks.heimdall.technet/api/mcp";
                            tokenFile = secret (if hasXTasksToken then "x_tasks_codex_token" else "x_tasks_access_token");
                            collector = "x-tasks";
                        }
                        {
                            id = "trilium";
                            name = "Trilium";
                            address = "https://trilium.heimdall.technet/mcp";
                            tokenFile = secret "trilium_etapi_token";
                            collector = "trilium";
                        }
                    ];
                };

                # X-App's programs.codex installs the app set to sync on its port (27771) and opens it on TCP and UDP, with mDNS
                programs.codex = {
                    enable = true;
                    openFirewall = true;
                };

                home-manager.users.beatlink.home = {
                    persistence."/Storage/Apps/Core/CODEX".directories = [ ".config/codex" ];
                };
            }

            (lib.mkIf cfg.localModels.enable {
                nix.settings = {
                    extra-substituters = [ "https://cache.nixos-cuda.org" ];
                    extra-trusted-public-keys = [
                        "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
                    ];
                };

                home-manager.users.beatlink.systemd.user.services.codex-llm = {
                    Unit.Description = "CODEX local model router (llama-swap)";
                    Service = {
                        Slice = "background.slice";
                        ExecStart = "${pkgs.llama-swap}/bin/llama-swap --listen 127.0.0.1:${toString chat_port} --config ${swap_config}";
                        Restart = "on-failure";
                        RestartSec = 5;
                    };
                    Install.WantedBy = [ "default.target" ];
                };

                technet.apps.programming.qwenCode.systemDefaults = {
                    "$version" = 4;
                    modelProviders.openai = [
                        {
                            id = "qwen4-35b-a3b";
                            name = "Qwen4-35B-A3B UD-IQ3_XXS (Local)";
                            baseUrl = "http://127.0.0.1:${toString chat_port}/v1";
                            envKey = "LOCAL_LLAMA_SWAP_API_KEY";
                            generationConfig.contextWindowSize = 32768;
                        }
                    ];
                    security.auth.selectedType = "openai";
                    model.name = "qwen4-35b-a3b";
                    env.LOCAL_LLAMA_SWAP_API_KEY = "not-needed";
                };
            })
        ]
    );
}
