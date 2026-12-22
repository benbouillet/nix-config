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
    image = "ghcr.io/open-webui/open-webui:v0.14.3-slim@sha256:89dc128359c27d7380dc6096b03a53d3a5e9740289e859086b25acd1a3762b47";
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

      AUDIO_STT_ENGINE = "openai";
      AUDIO_STT_OPENAI_API_BASE_URL = "http://${globals.hosts.chewie.tailscale}:${toString globals.ports.litellm}/v1";
      AUDIO_STT_MODEL = "cohere-transcribe-2.0";

      AUDIO_TTS_ENGINE = "openai";
      AUDIO_TTS_OPENAI_API_BASE_URL = "http://${globals.hosts.chewie.tailscale}:${toString globals.ports.litellm}/v1";
      AUDIO_TTS_MODEL = "kokoro:82m";
      AUDIO_TTS_VOICE = "ff_siwis";

      ENABLE_VERSION_UPDATE_CHECK = "false";
      ENABLE_OTEL = "false";
      OFFLINE_MODE = "false";
      ENABLE_RUNTIMES = "false";
      ENABLE_PIP_INSTALL_FRONTMATTER_REQUIREMENTS = "false";
      ENABLE_PLUGINS = "false";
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
      ENABLE_TOOL_SERVERS = "false";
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
