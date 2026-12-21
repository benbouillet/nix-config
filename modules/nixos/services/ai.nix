{
  pkgs,
  globals,
  ...
}:
let
  modelFiles = {
    "qwen38-27b-ud-q4-k-xl" = pkgs.fetchurl {
      url = "https://huggingface.co/unsloth/Qwen3.8-27B-GGUF/resolve/main/Qwen3.8-27B-UD-Q4_K_XL.gguf";
      hash = "sha256-PyJweQA63SURQ35bHpSBLjYzhSJb9qm0ewBUpyvIsB4=";
    };
    "gemma4-26b-instruct" = pkgs.fetchurl {
      url = "https://huggingface.co/unsloth/gemma-4-26B-A4B-it-GGUF/resolve/main/gemma-4-26B-A4B-it-UD-Q4_K_XL.gguf";
      hash = "sha256-73KMjgwzf9EGe5R68Abjip7yQZ5W/s7U/Sm0vwY24ww=";
    };
    "qwen38-27b-basalt" = pkgs.fetchurl {
      url = "https://huggingface.co/jesdga/Qwen3.8-27B-Basalt/resolve/2b4051a94750193c174963a80151c6cec9ccd90c/Qwen3.8-27B-QUASAR-NVFP4.basalt";
      hash = "sha256-XsiecbS9Rhpav2B4JdPNmedNJHa4ugh/1pDwmgZ5Gbo=";
    };
    "qwen4-35b-a3b-basalt" = pkgs.fetchurl {
      url = "https://huggingface.co/jesdga/Qwen4-35B-A3B-Basalt/resolve/fde27ca96fb02865c677d689a453ae23e826ddfb/Qwen4-35B-A3B-NVFP4.basalt";
      hash = "sha256-CbyTGxp7jiVE/MK52MVn9y53j9S0y60NfCH3p049B8A=";
    };
    "qwen38-flash-next-basalt" = pkgs.fetchurl {
      url = "https://huggingface.co/jesdga/Qwen3.8-Flash-Next-Basalt/resolve/04e6599c57eb043058f1514ce4491f0b730601f3/Qwen3.8-FN-UD-IQ3_XXS.basalt";
      hash = "sha256-tZs1AAQJ56Dx7KquLWwcu9SpM2lxg8/6RyT13PHdmhE=";
    };
  };

  chatTemplateFile = {
    qwen38 = pkgs.fetchurl {
      url = "https://huggingface.co/froggeric/Qwen-Fixed-Chat-Templates/resolve/main/chat_template.jinja";
      hash = "sha256-5XaEuuQVYhGlVHPFpjvpdqQFo3q1vlrg5avx31NJxLI=";
    };
  };

in
{
  services.llama-swap = {
    enable = true;
    listenAddress = globals.hosts.chewie.tailscale;
    port = globals.ports.llama-swap;
    settings = {
      healthCheckTimeout = 120;
      logToStdout = "both";
      models = {
        "qwen3.8:27b" = {
          name = "qwen3.8:27b";
          ttl = 3600;
          cmd = ''
            ${pkgs.lib.getExe' pkgs.llama-cpp "llama-server"} \
            --port ''${PORT} \
            -m ${modelFiles."qwen38-27b-ud-q4-k-xl"} \
          ''
          # --- runtime ---
          + ''
            --no-webui \
            --parallel 1 \
          ''
          # --- offload / compute ---
          + ''
            --n-gpu-layers 9999 \
            --flash-attn on \
            --split-mode none \
            --threads 4 \
            --threads-batch 4 \
            --kv-offload \
          ''
          # --- context / batching ---
          + ''
            --ctx-size 131072 \
            --batch-size 2048 \
            --ubatch-size 512 \
          ''
          # --- kv cache ---
          + ''
            --cache-type-k "q8_0" \
            --cache-type-v "q8_0" \
          ''
          # --- prompt cache ---
          + ''
            --cache-prompt \
            --cache-ram 16384 \
            --cache-idle-slots \
            --slot-prompt-similarity 0.10 \
          ''
          # --- observability ---
          + ''
            --metrics \
          ''
          # --- sampling ---
          + ''
            --temp 1.0 \
            --top-p 0.95 \
            --top-k 20 \
            --min-p 0.0 \
            --presence-penalty 0.0 \
            --repeat-penalty 1.0 \
            --n-predict 8192 \
          ''
          # --- speculative decoding ---
          + ''
            --spec-type draft-mtp \
            --spec-draft-n-max 2 \
            --spec-draft-p-min 0.0 \
          ''
          # --- reasoning ---
          + ''
            --reasoning auto \
            --reasoning-budget 8192 \
          ''
          # --- chat template ---
          + ''
            --jinja \
            --chat-template-file ${chatTemplateFile.qwen38} \
            --chat-template-kwargs '{"reasoning_effort": "medium"}'
          '';
        };
        "gemma4-26b-instruct" = {
          name = "gemma4-26b-instruct";
          ttl = 3600;
          cmd = ''
            ${pkgs.lib.getExe' pkgs.llama-cpp "llama-server"} \
            --port ''${PORT} \
            -m ${modelFiles."gemma4-26b-instruct"} \
            --no-webui \
            --parallel 1 \
            --ctx-size 131072 \
            --cache-prompt \
            --cache-ram 16384 \
            --cache-idle-slots \
            --slot-prompt-similarity 0.10 \
            --n-gpu-layers 9999 \
            --flash-attn on \
            --split-mode none \
            --threads 4 \
            --threads-batch 4 \
            --kv-offload \
            --batch-size 2048 \
            --ubatch-size 512 \
            --cache-type-k "q8_0" \
            --cache-type-v "q8_0" \
            --metrics \
            --temp 1.0 \
            --top-p 0.95 \
            --top-k 64 \
            --min-p 0.0 \
            --presence-penalty 1.0 \
            --repeat-penalty 1.0 \
            --jinja \
            --chat-template-kwargs '{"enable_thinking":true}'
          '';
        };
        "qwen3.8:27b-basalt" = {
          name = "qwen3.8:27b-basalt";
          ttl = 3600;
          unloadTimeout = 30;
          env = [
            "HOME=/var/cache/llama-swap"
            "XDG_CACHE_HOME=/var/cache/llama-swap"
          ];
          cmd = ''
            ${pkgs.lib.getExe (pkgs.callPackage ../../../packages/basalt-inference.nix { })} \
            serve ${modelFiles."qwen38-27b-basalt"} \
            --alias qwen3.8:27b-basalt \
            --host 127.0.0.1 \
            --allowed-host ai.${globals.domain} \
            --port ''${PORT} \
            --health-loading 503 \
            --kv int8 \
            --max-context 98304
          '';
        };
        "qwen4:35b-a3b-basalt" = {
          name = "qwen4:35b-a3b-basalt";
          ttl = 3600;
          unloadTimeout = 30;
          env = [
            "HOME=/var/cache/llama-swap"
            "XDG_CACHE_HOME=/var/cache/llama-swap"
          ];
          cmd = ''
            ${pkgs.lib.getExe (pkgs.callPackage ../../../packages/basalt-inference.nix { })} \
            serve ${modelFiles."qwen4-35b-a3b-basalt"} \
            --alias qwen4:35b-a3b-basalt \
            --host 127.0.0.1 \
            --allowed-host ai.${globals.domain} \
            --port ''${PORT} \
            --health-loading 503 \
            --kv int8 \
            --max-context 262144 \
            --vision dynamic
          '';
        };
        "qwen3.8:flash-next-basalt" = {
          name = "qwen3.8:flash-next-basalt";
          ttl = 3600;
          unloadTimeout = 30;
          env = [
            "HOME=/var/cache/llama-swap"
            "XDG_CACHE_HOME=/var/cache/llama-swap"
          ];
          cmd = ''
            ${pkgs.lib.getExe (pkgs.callPackage ../../../packages/basalt-inference.nix { })} \
            serve ${modelFiles."qwen38-flash-next-basalt"} \
            --alias qwen3.8:flash-next-basalt \
            --host 127.0.0.1 \
            --allowed-host ai.${globals.domain} \
            --port ''${PORT} \
            --health-loading 503 \
            --kv int8 \
            --max-context 262144 \
            --vision dynamic
          '';
        };
        "kokoro:82m" = {
          name = "kokoro:82m";
          ttl = 0;
          concurrencyLimit = 1;
          useModelName = "kokoro";
          proxy = "http://127.0.0.1:18880";
          checkEndpoint = "/health";
          filters.setParams."voice?" = "af_heart";
          cmd = "${pkgs.coreutils}/bin/sleep infinity";
        };
      };
      routing = {
        router = {
          use = "group";
          settings.groups = {
            llm = {
              swap = true;
              exclusive = false;
              members = [
                "qwen3.8:27b"
                "gemma4-26b-instruct"
                "qwen3.8:27b-basalt"
                "qwen4:35b-a3b-basalt"
                "qwen3.8:flash-next-basalt"
              ];
            };
            tts = {
              swap = false;
              exclusive = false;
              members = [ "kokoro:82m" ];
            };
          };
        };
      };
    };
  };
}
