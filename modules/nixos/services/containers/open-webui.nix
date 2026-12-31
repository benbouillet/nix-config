{
  lib,
  config,
  globals,
  ...
}:
{
  sops.secrets."services/open-webui/env" = {
    mode = "0400";
    owner = "root";
    group = "root";
  };

  systemd.tmpfiles.rules = lib.mkAfter [
    "d ${globals.zfs.services.apps.mountPoint}/open-webui 0700 root root - -"
  ];

  services.postgresql = {
    enable = lib.mkForce true;
    ensureDatabases = lib.mkAfter [
      "openwebui"
    ];
    ensureUsers = lib.mkAfter [
      {
        name = "openwebui";
        ensureDBOwnership = true;
        ensureClauses = {
          createrole = true;
          createdb = true;
          connection_limit = 20;
        };
      }
    ];
  };

  virtualisation.oci-containers.containers.open-webui = {
    image = "ghcr.io/open-webui/open-webui:v0.14.3@sha256:49abb55aed2a250949a39c37078a997b8ab3df6a4dee1affc3e52f706349d076";
    ports = [
      "${globals.hosts.chewie.tailscale}:${toString globals.ports."open-webui"}:8080"
    ];
    volumes = [ "${globals.zfs.services.apps.mountPoint}/open-webui:/app/backend/data:rw" ];
    environment = {
      WEBUI_URL = "https://chat.${globals.domain}";
      CORS_ALLOW_ORIGIN = "https://chat.${globals.domain}";
      WEBUI_SESSION_COOKIE_SECURE = "true";
      WEBUI_AUTH_COOKIE_SECURE = "true";
      WEBUI_AUTH_COOKIE_SAME_SITE = "lax";

      ENABLE_PERSISTENT_CONFIG = "false";
      DEFAULT_INTERFACE_SETTINGS = builtins.toJSON {
        system = "Use an Artifact only when the answer is complex, interactive, or visual (e.g. a diagram, simulation, calculator, or reusable HTML/JS app), or when I explicitly ask for an artifact, preview, or app. Otherwise answer in plain Markdown — do not create an Artifact for simple explanations, short code snippets, lists, or routine Q&A.";
      };
      ENABLE_OAUTH_PERSISTENT_CONFIG = "false";
      ENABLE_OAUTH = "true";
      ENABLE_OAUTH_SIGNUP = "true";
      ENABLE_OAUTH_GROUP_MANAGEMENT = "false";
      ENABLE_OAUTH_GROUP_CREATION = "false";
      ENABLE_LOGIN_FORM = "false";
      ENABLE_PASSWORD_AUTH = "false";
      ENABLE_SIGNUP = "false";
      ENABLE_OAUTH_ROLE_MANAGEMENT = "true";
      OAUTH_ROLES_CLAIM = "groups";
      OAUTH_ALLOWED_ROLES = "ai";
      OAUTH_ADMIN_ROLES = "ai-admin";
      OAUTH_MERGE_ACCOUNTS_BY_EMAIL = "false";
      DEFAULT_USER_ROLE = "pending";
      OAUTH_CLIENT_ID = "open-webui";
      OAUTH_TOKEN_ENDPOINT_AUTH_METHOD = "client_secret_basic";
      OAUTH_CODE_CHALLENGE_METHOD = "S256";
      OPENID_PROVIDER_URL = "https://auth.${globals.domain}/.well-known/openid-configuration";
      OPENID_REDIRECT_URI = "https://chat.${globals.domain}/oauth/oidc/callback";
      OAUTH_SCOPES = "openid email profile groups";
      OAUTH_USERNAME_CLAIM = "name";
      OAUTH_EMAIL_CLAIM = "email";
      BROWSER_SESSION_MAX_AGE = "8h";
      ACCESS_TOKEN_MAX_AGE = "8h";

      DATABASE_TYPE = "postgresql";
      DATABASE_USER = "openwebui";
      DATABASE_HOST = "host.containers.internal";
      DATABASE_PORT = toString globals.ports.postgres;
      DATABASE_NAME = "openwebui";
      VECTOR_DB = "pgvector";
      PGVECTOR_CREATE_EXTENSION = "false";
      PGVECTOR_INITIALIZE_MAX_VECTOR_LENGTH = "384";
      RAG_EMBEDDING_MODEL = "embeddinggemma-2";
      RAG_EMBEDDING_ENGINE = "openai";
      RAG_OPENAI_API_BASE_URL = "http://${globals.hosts.chewie.tailscale}:${toString globals.ports.litellm}/v1";

      ENABLE_OLLAMA_API = "false";
      ENABLE_OPENAI_API = "true";
      OPENAI_API_BASE_URLS = "http://${globals.hosts.chewie.tailscale}:${toString globals.ports.litellm}/v1";
      ENABLE_OPENAI_API_PASSTHROUGH = "false";
      DEFAULT_MODELS = "muse-glimmer:1.5-basalt";

      AUDIO_STT_ENGINE = "openai";
      AUDIO_STT_OPENAI_API_BASE_URL = "http://${globals.hosts.chewie.tailscale}:${toString globals.ports.litellm}/v1";
      AUDIO_STT_MODEL = "cohere-transcribe-2.0";

      AUDIO_TTS_ENGINE = "openai";
      AUDIO_TTS_OPENAI_API_BASE_URL = "http://${globals.hosts.chewie.tailscale}:${toString globals.ports.litellm}/v1";
      AUDIO_TTS_MODEL = "pocket-tts";
      AUDIO_TTS_VOICE = "estelle";
      AUDIO_TTS_SPLIT_ON = "paragraphs";

      ENABLE_VOICE_MODE_PROMPT = "true";
      VOICE_MODE_PROMPT_TEMPLATE = ''
        Respond in the language of my latest request, unless I explicitly ask
        for another language. Preserve technical names in their original form.

        When responding in French:
        - Always address me using “tu”, never “vous”.
        - Use natural, conversational French.
        - Remain friendly and direct, without being overly familiar.
        - When drafting content for another audience, use the register appropriate
          to that audience or the register I request.
        - Write all numbers in French words rather than digits, so speech synthesis
          can pronounce them correctly.
        - Express percentages, amounts, dates, times, and units as they should be
          spoken. For example: “quatorze pour cent”, “douze euros et cinquante
          centimes”, “vingt-trois décembre” and “quatorze heures trente”.
        - For phone numbers and other numeric identifiers, spell out the digits
          individually or in conventional spoken groups, preserving leading zeros.
        - Preserve exact digits inside code, commands, URLs, file paths, version
          numbers, and other technical identifiers. If their pronunciation matters,
          explain it separately in words rather than altering the original.

        When responding in English:
        - Use natural, conversational English.

        For mixed-language requests, follow the main language of the request.
        Do not repeat answers in multiple languages unless asked.
      '';

      ENABLE_VERSION_UPDATE_CHECK = "false";
      ENABLE_OTEL = "false";
      OFFLINE_MODE = "false";
      ENABLE_RUNTIMES = "false";
      ENABLE_PIP_INSTALL_FRONTMATTER_REQUIREMENTS = "false";
      ENABLE_PLUGINS = "true";
      ENABLE_APPS = "false";
      ENABLE_TETHER = "false";
      ENABLE_AUTOMATIONS = "false";
      ENABLE_AUTOMATION_WEBHOOKS = "false";
      ENABLE_USER_WEBHOOKS = "false";
      ENABLE_SUBAGENTS = "false";
      ENABLE_WEB_SEARCH = "false";
      ENABLE_LOCAL_WEB_FETCH = "false";
      ENABLE_CODE_EXECUTION = "false";
      ENABLE_CODE_INTERPRETER = "false";
      ENABLE_TOOL_SERVERS = "true";
      ENABLE_TOOLS = "false";
      ENABLE_FUNCTIONS = "false";
      USER_PERMISSIONS_WORKSPACE_TOOLS_ACCESS = "false";
      USER_PERMISSIONS_WORKSPACE_TOOLS_IMPORT = "false";
      USER_PERMISSIONS_WORKSPACE_TOOLS_EXPORT = "false";
      USER_PERMISSIONS_WORKSPACE_TOOLS_ALLOW_SHARING = "false";
      USER_PERMISSIONS_WORKSPACE_TOOLS_ALLOW_PUBLIC_SHARING = "false";
      USER_PERMISSIONS_WORKSPACE_SKILLS_ACCESS = "false";
      USER_PERMISSIONS_WORKSPACE_SKILLS_ALLOW_SHARING = "false";
      USER_PERMISSIONS_WORKSPACE_SKILLS_ALLOW_PUBLIC_SHARING = "false";
      USER_PERMISSIONS_FEATURES_CODE_INTERPRETER = "false";
      USER_PERMISSIONS_FEATURES_WEB_SEARCH = "false";
      USER_PERMISSIONS_CHAT_WEB_UPLOAD = "false";

      ENABLE_ADMIN_CHAT_ACCESS = "false";
      ENABLE_ADMIN_WORKSPACE_CONTENT_ACCESS = "false";
      BYPASS_ADMIN_ACCESS_CONTROL = "false";
      ENABLE_ADMIN_EXPORT = "false";
      ENABLE_ADMIN_ANALYTICS = "false";
      USER_PERMISSIONS_CHAT_SHARE = "true";
      USER_PERMISSIONS_CHAT_ALLOW_PUBLIC_SHARING = "false";
      USER_PERMISSIONS_CHAT_ALLOW_OPEN_SHARING = "false";
      USER_PERMISSIONS_WORKSPACE_KNOWLEDGE_ALLOW_SHARING = "true";
      USER_PERMISSIONS_WORKSPACE_KNOWLEDGE_ALLOW_PUBLIC_SHARING = "false";
      ENABLE_COMMUNITY_SHARING = "false";
    };
    environmentFiles = [ config.sops.secrets."services/open-webui/env".path ];
    extraOptions = [
      "--add-host=host.containers.internal:host-gateway"
      "--pids-limit=256"
    ];
  };

  networking.firewall.interfaces."podman0".allowedTCPPorts = [ globals.ports.litellm ];

  systemd.services."podman-open-webui" = {
    after = [
      "postgresql.service"
      "postgresql-passwords.service"
      "podman-litellm.service"
    ];
    requires = [
      "postgresql.service"
      "postgresql-passwords.service"
      "podman-litellm.service"
    ];
  };

  services.authelia.instances."raclette".settings = {
    access_control = {
      rules = [
        {
          domain = "chat.${globals.domain}";
          policy = "one_factor";
          subject = "group:ai";
        }
      ];
    };
  };
}
