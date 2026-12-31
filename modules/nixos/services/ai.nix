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
    "muse-glimmer-1.5-basalt" = pkgs.fetchurl {
      url = "https://huggingface.co/jesdga/Muse-Glimmer-1.5-Basalt/resolve/cc9927ff66a17699b784c3840ca2537e61a841d3/Muse-Glimmer-1.5-30B-NVFP4.basalt";
      hash = "sha256-geIt4oHoaHkzPtyR9aCxyeC72YxY+abaATkhJgyrOF4=";
    };
    "embeddinggemma-2" = pkgs.fetchurl {
      url = "https://huggingface.co/ggml-org/embeddinggemma-2-GGUF/resolve/6ea3e3a309d12a4779cfda98b8c19800d2d5da71/embeddinggemma-2-BF16.gguf";
      hash = "sha256-aLrinWL7jH0j6Y0h/UZidT3dY25rYrinDf4FmphE8hY=";
    };
    "cohere-transcribe-2.0" = pkgs.fetchurl {
      url = "https://huggingface.co/ggml-org/cohere-transcribe-2.0-GGUF/resolve/b26fe47af11efd31155c56ae45299a56840fcfb8/cohere-transcribe-2.0-Q4_K_M.gguf";
      hash = "sha256-5KJwIqvXMg7KBI/9svkn2ECU4N7HTVTYLjMuM3h+GQg=";
    };
    "cohere-transcribe-2.0-mmproj" = pkgs.fetchurl {
      url = "https://huggingface.co/ggml-org/cohere-transcribe-2.0-GGUF/resolve/b26fe47af11efd31155c56ae45299a56840fcfb8/mmproj-cohere-transcribe-2.0-Q8_0.gguf";
      hash = "sha256-DkVK+gvmehvQub2e4E3dPtrsYToLpwnQ75sGcAC5Sno=";
    };
  };

  cohereTranscribeChatTemplate = pkgs.writeText "cohere-transcribe-2.0-chat-template.jinja" ''
    {%- set ns = namespace(task='<|clean|><|unklang|>') -%}
    {%- for message in messages -%}
    {%- if message['role'] == 'system' -%}{%- set ns.task = message['content'] | replace('<|verbatim|>', '<|clean|>') -%}
    {%- elif message['role'] == 'user' -%}{{- message['content'] -}}
    {%- endif -%}
    {%- endfor -%}
    {{- '<|startofcontext|><|startoftranscript|><|pnc|>' ~ ns.task -}}
  '';

  chatTemplateFile = {
    qwen38 = pkgs.fetchurl {
      url = "https://huggingface.co/froggeric/Qwen-Fixed-Chat-Templates/resolve/main/chat_template.jinja";
      hash = "sha256-5XaEuuQVYhGlVHPFpjvpdqQFo3q1vlrg5avx31NJxLI=";
    };
  };

in
{
  networking.firewall.interfaces."podman0".allowedTCPPorts = [
    globals.ports.llama-swap
  ];

  services.llama-swap = {
    enable = true;
    listenAddress = "0.0.0.0";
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
            --allowed-host host.containers.internal \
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
            --allowed-host host.containers.internal \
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
            --allowed-host host.containers.internal \
            --port ''${PORT} \
            --health-loading 503 \
            --kv int8 \
            --max-context 262144 \
            --vision dynamic
          '';
        };
        "muse-glimmer:1.5-basalt" = {
          name = "muse-glimmer:1.5-basalt";
          ttl = 3600;
          unloadTimeout = 30;
          env = [
            "HOME=/var/cache/llama-swap"
            "XDG_CACHE_HOME=/var/cache/llama-swap"
          ];
          cmd = ''
            ${pkgs.lib.getExe (pkgs.callPackage ../../../packages/basalt-inference.nix { })} \
            serve ${modelFiles."muse-glimmer-1.5-basalt"} \
            --alias muse-glimmer:1.5-basalt \
            --host 127.0.0.1 \
            --allowed-host host.containers.internal \
            --port ''${PORT} \
            --health-loading 503 \
            --kv int8 \
            --max-context 262144 \
            --vision dynamic
          '';
        };
        "embeddinggemma-2" = {
          name = "embeddinggemma-2";
          ttl = 0;
          cmd = ''
            ${pkgs.lib.getExe' pkgs.llama-cpp "llama-server"} \
            --host 127.0.0.1 \
            --port ''${PORT} \
            -m ${modelFiles."embeddinggemma-2"} \
            --no-webui \
            --no-mmproj \
            --parallel 1 \
            --embedding \
            --pooling mean \
            --device none \
            --n-gpu-layers 0 \
            --no-op-offload \
            --no-kv-offload \
            --threads 4 \
            --threads-batch 4 \
            --ctx-size 8192 \
            --batch-size 8192 \
            --ubatch-size 8192
          '';
        };
        "cohere-transcribe-2.0" = {
          name = "cohere-transcribe-2.0";
          ttl = 0;
          cmd = ''
            ${pkgs.lib.getExe' pkgs.llama-cpp "llama-server"} \
            --host 127.0.0.1 \
            --port ''${PORT} \
            -m ${modelFiles."cohere-transcribe-2.0"} \
            --mmproj ${modelFiles."cohere-transcribe-2.0-mmproj"} \
            --jinja \
            --chat-template-file ${cohereTranscribeChatTemplate} \
            --no-webui \
            --parallel 1 \
            --device none \
            --n-gpu-layers 0 \
            --no-op-offload \
            --no-kv-offload \
            --mmproj-device none \
            --no-mmproj-offload \
            --threads 4 \
            --threads-batch 4 \
            --ctx-size 8192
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
        "pocket-tts" = {
          name = "pocket-tts";
          ttl = 0;
          concurrencyLimit = 10;
          checkEndpoint = "/health";
          env = [
            "HOME=/var/cache/llama-swap"
            "XDG_CACHE_HOME=/var/cache/llama-swap"
            "HF_HOME=/var/cache/llama-swap/huggingface"
          ];
          cmd = ''
            ${pkgs.lib.getExe (pkgs.callPackage ../../../packages/pocket-tts-openai/package.nix { })} \
            --port ''${PORT}
          '';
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
                "muse-glimmer:1.5-basalt"
              ];
            };
            tts = {
              swap = false;
              exclusive = false;
              members = [
                "kokoro:82m"
                "pocket-tts"
              ];
            };
            embeddings = {
              swap = false;
              exclusive = false;
              members = [ "embeddinggemma-2" ];
            };
            transcription = {
              swap = false;
              exclusive = false;
              members = [ "cohere-transcribe-2.0" ];
            };
          };
        };
      };
    };
  };
}
