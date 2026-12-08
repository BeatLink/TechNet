# CODEX Local Models ##################################################################################################################################
#
# One llama-swap router on CODEX's declared port starts Inkling 2 Mini or Qwen4-35B-A3B (PolyStrata) or Ternary Bonsai 2.5 27B (llama.cpp) on demand.
# The router stays resident with no model loaded until a request arrives, swaps between models on its own, and unloads the active model after 15m idle.
# Each running model holds /run/user/1000/codex-gpu.lock, so no other session loads the 4 GB GPU underneath it.
#

{ pkgs, ... }:
let
    models = "/Storage/Files/Projects/X-Tech-Laboratories/CODEX/models";

    # Odin's dGPU is an 8.6 part, so one architecture keeps the CUDA build short
    llama = (pkgs.llama-cpp.override { cudaSupport = true; }).overrideAttrs (previous: {
        cmakeFlags = previous.cmakeFlags ++ [ "-DCMAKE_CUDA_ARCHITECTURES=86" ];
    });

    polystrata = pkgs.callPackage ./polystrata.nix { };

    flock = "${pkgs.util-linux}/bin/flock /run/user/1000/codex-gpu.lock";
    chat_port = 18082;

    # PolyStrata keeps the model's tokenizer, run config, log and expert counts here
    inkling_state = "/home/beatlink/.local/state/polystrata/inkling-2-mini-ud-q2_k_xl";
    inkling_model = "${models}/Inkling-2-Mini-UD-Q2_K_XL.gguf";

    # PolyStrata setup's run config for this file on a card that holds few of its experts
    inkling_config = pkgs.writeText "strata-inkling-2-mini.json" (builtins.toJSON {
        exe = polystrata.engine;
        args = [
            "--model" inkling_model
            "--max-context" "98304"
            "--expert-profile" "${inkling_state}/expert-profile.txt"
            "--attn-requant" "q5_k"
            "--loop-bf16"
            "--tail-skip" "4"
            "--kv" "fp8"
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
    });

    # Prepares the tokenizer once and execs PolyStrata on the port llama-swap assigns
    poly_run = name: model: state: config: pkgs.writeShellScript "polystrata-${name}-run" ''
        set -euo pipefail
        mkdir -p ${state}
        [ -e ${state}/tokenizer/vocab.json ] || ${polystrata}/bin/polystrata-prepare ${model} ${state}
        install -m 644 ${config} ${state}/strata.json
        exec ${flock} ${polystrata}/bin/polystrata-serve ${state}/strata.json "$1"
    '';

    inkling_run = poly_run "inkling" inkling_model inkling_state inkling_config;

    qwen4_state = "/home/beatlink/.local/state/polystrata/qwen4-35b-a3b-ud-iq3_xxs";
    qwen4_model = "${models}/Qwen4-35B-A3B-UD-IQ3_XXS-00001-of-00002.gguf";

    # BasinKV keeps a fixed hot KV slab in 4 GB VRAM, --ple-direct streams the 20B Engram table from NVMe, and --no-draft saves VRAM
    qwen4_config = pkgs.writeText "strata-qwen4-35b-a3b.json" (builtins.toJSON {
        exe = polystrata.engine;
        args = [
            "--model" qwen4_model
            "--max-context" "32768"
            "--expert-profile" "${qwen4_state}/expert-profile.txt"
            "--no-draft"
            "--basinkv"
            "--ple-direct"
            "--stage-ring" "1"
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
    });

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
    nix.settings = {
        extra-substituters = [ "https://cache.nixos-cuda.org" ];
        extra-trusted-public-keys = [ "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M=" ];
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
}
