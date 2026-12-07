# CODEX Local Models ##################################################################################################################################
#
# A server each for Inkling 2 Mini and Qwen4-35B-A3B (PolyStrata), and Ternary Bonsai 2.5 27B (llama.cpp), as user units the owner starts by hand.
# Every chat model answers on one port, the one CODEX is declared with, so the one running is the one CODEX uses; starting one stops the others.
# A chat model holds /run/user/1000/codex-gpu.lock while it runs, so no other session loads the 4 GB GPU underneath it.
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

    # The tokenizer is read from the GGUF once; the config is copied so the server can save its settings beside it
    poly_prepare = name: model: state: config: pkgs.writeShellScript "polystrata-${name}-prepare" ''
        mkdir -p ${state}
        [ -e ${state}/tokenizer/vocab.json ] || ${polystrata}/bin/polystrata-prepare ${model} ${state}
        install -m 644 ${config} ${state}/strata.json
    '';

    inkling_prepare = poly_prepare "inkling" inkling_model inkling_state inkling_config;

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

    qwen4_prepare = poly_prepare "qwen4" qwen4_model qwen4_state qwen4_config;

    chat = { description, others, exec, prepare ? null }: {
        Unit = {
            Description = "CODEX local model (${description})";
            Conflicts = map (name: "${name}.service") others;
        };
        Service = {
            Slice = "background.slice";
            ExecStart = "${flock} ${exec}";
            Restart = "no";
        } // (if prepare == null then { } else { ExecStartPre = "${prepare}"; });
    };
in
{
    nix.settings = {
        extra-substituters = [ "https://cache.nixos-cuda.org" ];
        extra-trusted-public-keys = [ "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M=" ];
    };

    home-manager.users.beatlink.systemd.user.services = {
        # PolyStrata runs the looped layers itself and keeps most experts in RAM beside the 4 GB card
        codex-llm-inkling = chat {
            description = "Inkling 2 Mini";
            others = [ "codex-llm-qwen" "codex-llm-bonsai" ];
            prepare = inkling_prepare;
            exec = "${polystrata}/bin/polystrata-serve ${inkling_state}/strata.json ${toString chat_port}";
        };

        codex-llm-qwen = chat {
            description = "Qwen4-35B-A3B";
            others = [ "codex-llm-inkling" "codex-llm-bonsai" ];
            prepare = qwen4_prepare;
            exec = "${polystrata}/bin/polystrata-serve ${qwen4_state}/strata.json ${toString chat_port}";
        };

        # The Q2_0 file runs on stock llama.cpp from b11556 (https://huggingface.co/prism-ml/Ternary-Bonsai-2.5-27B-GGUF), with its card's sampling;
        # GPU layers left to the build's fit, the one setting that loaded on Odin
        codex-llm-bonsai = chat {
            description = "Ternary Bonsai 2.5 27B";
            others = [ "codex-llm-inkling" "codex-llm-qwen" ];
            exec = "${llama}/bin/llama-server --host 127.0.0.1 --port ${toString chat_port} --model ${models}/Ternary-Bonsai-2.5-27B-Q2_0.gguf --alias ternary-bonsai-2.5-27b -fa on -ctk q8_0 -ctv q8_0 -c 32768 -t 6 -b 512 -ub 512 --parallel 1 --jinja --reasoning-format auto --temp 1.0 --top-p 0.95 --top-k 20 --min-p 0";
        };
    };
}
