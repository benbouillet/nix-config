{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  mattPocockSkillNames = [
    "engineering/code-review"
    "engineering/codebase-design"
    "engineering/diagnosing-bugs"
    "engineering/domain-modeling"
    "engineering/grill-with-docs"
    "engineering/implement-spec"
    "engineering/implement"
    "engineering/improve-codebase-architecture"
    "engineering/pr"
    "engineering/prototype"
    "engineering/research"
    "engineering/retro"
    "engineering/to-spec"
    "engineering/to-tickets"
    "engineering/triage"
    "engineering/wayfinder"
    "productivity/grill-me"
    "productivity/grilling"
    "productivity/handoff"
    "productivity/teach"
    "productivity/to-questionnaire"
    "productivity/wait-what"
    "productivity/writing-for-agents"
  ];
  mattPocockSkills = inputs.mattpocock-skills;
  localSkills = lib.mapAttrs (name: _: ./skills/${name}) (
    lib.filterAttrs (_: type: type == "directory") (builtins.readDir ./skills)
  );
  skills =
    localSkills // lib.genAttrs mattPocockSkillNames (name: "${mattPocockSkills}/skills/${name}");
in
{
  home.activation.removeOpencodeBackup = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    rm -f /home/ben/.config/opencode/opencode.json.backup
  '';

  sops.secrets."ai/openrouter_api_key" = { };
  sops.secrets."ai/sunday_litellm_api_key" = { };
  sops.secrets."ai/sunday_n8n_api_key" = { };
  sops.secrets."ai/sunday_linear_api_key" = { };
  sops.secrets."ai/paperless_ai_mcp_api_key" = { };
  sops.secrets."litellm/opencode-api-key" = { };

  sops.templates."opencode/auth.json" = {
    mode = "0400";
    content = ''
      {
        "litellm-r4clette": {
          "type": "api",
          "key": "${config.sops.placeholder."litellm/opencode-api-key"}"
        }
      }
    '';
  };

  home.file.".local/share/opencode/auth.json" = {
    source = config.lib.file.mkOutOfStoreSymlink config.sops.templates."opencode/auth.json".path;
  };

  home.sessionVariables.LITELLM_API_KEY = "$(cat ${
    config.sops.secrets."ai/sunday_litellm_api_key".path
  })";
  home.sessionVariables.N8N_API_KEY = "$(cat ${config.sops.secrets."ai/sunday_n8n_api_key".path})";
  home.sessionVariables.LINEAR_API_KEY = "$(cat ${
    config.sops.secrets."ai/sunday_linear_api_key".path
  })";
  home.sessionVariables.PAPERLESS_API_KEY = "$(cat ${
    config.sops.secrets."ai/paperless_ai_mcp_api_key".path
  })";

  home.packages = [
    pkgs.graphify
    pkgs.mcp-nixos
    pkgs.playwright-mcp
  ];

  programs.opencode = {
    enable = true;
    enableMcpIntegration = true;
    mutableSettings = true;
    tui = lib.mkForce { };

    settings = {
      autoshare = false;
      autoupdate = false;

      default_agent = "zeus";
      model = "litellm/deepseek.deepseek-v4-pro";
      small_model = "litellm/deepseek.deepseek-v4-flash";

      agents = {
        build.disabled = true;
        plan.disabled = true;
      };

      skills = { };
      permission = { };

      providers = {
        "litellm-r4clette" = {
          package = "@opencode/ai/providers/openai-compatible";
          name = "llama-cpp (chewie)";
          settings = {
            baseURL = "https://litellm.r4clette.com/v1";
          };
          models = {
            "qwen3.8:27b" = {
              name = "Qwen 3.8 27b (chewie)";
              limit = {
                context = 131072;
                output = 32768;
              };
              variants = [
                {
                  id = "low";
                  body.reasoning_effort = "low";
                }
                {
                  id = "medium";
                  body.reasoning_effort = "medium";
                }
                {
                  id = "xhigh";
                  body.reasoning_effort = "xhigh";
                }
              ];
            };
            "qwen3.8:27b-basalt" = {
              name = "Qwen 3.8 27B Basalt (chewie)";
              limit = {
                context = 98304;
                output = 32768;
              };
              variants = [
                {
                  id = "low";
                  body.reasoning_effort = "low";
                }
                {
                  id = "medium";
                  body.reasoning_effort = "medium";
                }
                {
                  id = "xhigh";
                  body.reasoning_effort = "xhigh";
                }
              ];
            };
            "qwen4:35b-a3b-basalt" = {
              name = "Qwen4 35B A3B Basalt (chewie)";
              capabilities.input = [
                "text"
                "image"
              ];
              limit = {
                context = 262144;
                output = 32768;
              };
              variants = [
                {
                  id = "low";
                  body.reasoning_effort = "low";
                }
                {
                  id = "medium";
                  body.reasoning_effort = "medium";
                }
                {
                  id = "xhigh";
                  body.reasoning_effort = "xhigh";
                }
              ];
            };
            "qwen3.8:flash-next-basalt" = {
              name = "Qwen 3.8 Flash-Next Basalt (chewie)";
              capabilities.input = [
                "text"
                "image"
              ];
              limit = {
                context = 262144;
                output = 32768;
              };
              variants = [
                {
                  id = "low";
                  body.reasoning_effort = "low";
                }
                {
                  id = "medium";
                  body.reasoning_effort = "medium";
                }
                {
                  id = "xhigh";
                  body.reasoning_effort = "xhigh";
                }
              ];
            };
            "muse-glimmer:1.5-basalt" = {
              name = "Muse Glimmer 1.5 Basalt (chewie)";
              capabilities.input = [
                "text"
                "image"
              ];
              capabilities.reasoning = {
                supported = true;
                effort = [
                  "low"
                  "medium"
                  "high"
                  "xhigh"
                ];
              };
              limit.context = 262144;
            };
            "gemma4-26b-instruct" = {
              name = "Gemma 4 26B-A4B Instruct (local)";
              limit = {
                context = 131072;
                output = 32768;
              };
            };
          };
        };
      };
      mcp.servers = {
        nixos = {
          disabled = true;
          type = "local";
          command = [ "mcp-nixos" ];
        };
        playwright = {
          disabled = true;
          type = "local";
          command = [ (lib.getExe pkgs.playwright-mcp) ];
        };
        paperless-ai = {
          disabled = true;
          type = "remote";
          url = "https://paperless-ai.r4clette.com/mcp";
          oauth = false;
          headers = {
            Authorization = "Bearer {env:PAPERLESS_API_KEY}";
          };
        };
      };

      watcher = {
        ignore = [
          "node_modules/**"
          "dist/**"
          ".git/**"
          ".terragrunt-cache/**"
        ];
      };
    };

    context = ./AGENTS.md;
    agents = ./agents;
    skills = skills;
    commands = ./commands;

    validateFiles.cli = true;

    cli = {
      theme.name = "stylix";
      plugins = [
        {
          package = "@leohenon/opencode-vim-plugin@0.2.0-beta.2";
          options = {
            enabled = true;
            toggle_key = "ctrl+shift+v";
            indicator = true;
          };
        }
      ];
      tabs = {
        mode = "off";
        scope = "global";
        layout = "horizontal";
        indicators = "status";
      };
      session = {
        sidebar = "hide";
        thinking = "hide";
        scrollbar = true;
        verbosity = "medium";
      };
    };
  };

  programs.zsh.shellAliases = {
    oc = "opencode";
  };
}
