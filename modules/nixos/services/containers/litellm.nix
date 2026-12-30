{
  lib,
  config,
  globals,
  pkgs,
  ...
}:
let
  litellmConfig = pkgs.writeText "litellm-config.yaml" ''
    general_settings:
      disable_env_credential_login: true
      disable_password_login_when_sso_enabled: true
      auto_redirect_ui_login_to_sso: true
      store_model_in_db: false
      store_prompts_in_spend_logs: true
      user_api_key_cache_ttl: 300
      alerting_args:
        outage_alert_ttl: 1800

    litellm_settings:
      request_timeout: 1800
      keepalive_seconds: 15
      callbacks: ["smtp_email"]
      drop_params: true
      json_logs: true
      enable_redis_auth_cache: true
      cache: true
      cache_params:
        type: redis
        host: os.environ/REDIS_HOST
        port: os.environ/REDIS_PORT
        password: os.environ/REDIS_PASSWORD
        namespace: "litellm.caching"

    model_list:
      - model_name: qwen3.8:27b
        litellm_params:
          model: openai/qwen3.8:27b
          api_base: http://host.containers.internal:${toString globals.ports.llama-swap}/v1
          api_key: foo
        model_info:
          max_input_tokens: 128000
          supports_reasoning: true

      - model_name: qwen3.8:27b-basalt
        litellm_params:
          model: openai/qwen3.8:27b-basalt
          api_base: http://host.containers.internal:${toString globals.ports.llama-swap}/v1
          api_key: foo
        model_info:
          max_input_tokens: 98304
          max_output_tokens: 32768

      - model_name: qwen4:35b-a3b-basalt
        litellm_params:
          model: openai/qwen4:35b-a3b-basalt
          api_base: http://host.containers.internal:${toString globals.ports.llama-swap}/v1
          api_key: foo
        model_info:
          max_input_tokens: 262144
          max_output_tokens: 32768
          supports_vision: true

      - model_name: qwen3.8:flash-next-basalt
        litellm_params:
          model: openai/qwen3.8:flash-next-basalt
          api_base: http://host.containers.internal:${toString globals.ports.llama-swap}/v1
          api_key: foo
        model_info:
          max_input_tokens: 262144
          max_output_tokens: 32768
          supports_vision: true

      - model_name: muse-glimmer:1.5-basalt
        litellm_params:
          model: openai/muse-glimmer:1.5-basalt
          api_base: http://host.containers.internal:${toString globals.ports.llama-swap}/v1
          api_key: foo
        model_info:
          max_input_tokens: 262144
          supports_vision: true

      - model_name: gemma4-26b-instruct
        litellm_params:
          model: openai/gemma4-26b-instruct
          api_base: http://host.containers.internal:${toString globals.ports.llama-swap}/v1
          api_key: foo
        model_info:
          max_input_tokens: 128000

      - model_name: embeddinggemma-2
        litellm_params:
          model: openai/embeddinggemma-2
          api_base: http://host.containers.internal:${toString globals.ports.llama-swap}/v1
          api_key: foo
        model_info:
          mode: embedding
          max_input_tokens: 8192

      - model_name: cohere-transcribe-2.0
        litellm_params:
          model: openai/cohere-transcribe-2.0
          response_format: json
          api_base: http://host.containers.internal:${toString globals.ports.llama-swap}/v1
          api_key: foo
        model_info:
          mode: audio_transcription

      - model_name: pocket-tts
        litellm_params:
          model: openai/pocket-tts
          api_base: http://host.containers.internal:${toString globals.ports.llama-swap}/v1
          api_key: foo
        model_info:
          mode: audio_speech
  '';
in
{
  sops.secrets."services/litellm/env" = {
    mode = "0400";
    owner = "root";
    group = "root";
  };

  services = {
    postgresql = {
      enable = lib.mkForce true;
      ensureDatabases = lib.mkAfter [
        "litellm"
      ];
      ensureUsers = lib.mkAfter [
        {
          name = "litellm";
          ensureDBOwnership = true;
          ensureClauses = {
            createrole = true;
            createdb = true;
            connection_limit = 20;
          };
        }
      ];
    };
  };

  virtualisation.oci-containers.containers = {
    "litellm" = {
      image = "docker.litellm.ai/berriai/litellm:1.116.0@sha256:3da50b8ad7c69c7188b1da1bde3c42f0b60d87abdf4d931a374e916dfc041c31";
      networks = [ "podman" ];
      ports = [
        "${globals.hosts.chewie.tailscale}:${toString globals.ports.litellm}:4000"
      ];
      volumes = [
        "${litellmConfig}:/app/config.yaml:ro"
      ];
      environment = {
        PROXY_BASE_URL = "https://litellm.${globals.domain}";
        REDIS_HOST = "host.containers.internal";
        REDIS_PORT = toString globals.ports.redis;
        SMTP_HOST = "smtp.protonmail.ch";
        SMTP_TLS = "True";
        SMTP_PORT = "587";
        SMTP_SENDER_EMAIL = "admin@${globals.domain}";
        SMTP_USERNAME = "admin@${globals.domain}";
        GENERIC_CLIENT_ID = "litellm";
        GENERIC_AUTHORIZATION_ENDPOINT = "https://auth.${globals.domain}/api/oidc/authorization";
        GENERIC_TOKEN_ENDPOINT = "https://auth.${globals.domain}/api/oidc/token";
        GENERIC_USERINFO_ENDPOINT = "https://auth.${globals.domain}/api/oidc/userinfo";
        GENERIC_SCOPE = "openid email profile litellm-role";
        GENERIC_USER_ID_ATTRIBUTE = "sub";
        GENERIC_INCLUDE_TOKEN_CLAIMS = "true";
        GENERIC_CLIENT_USE_PKCE = "true";
        GENERIC_USER_ROLE_ATTRIBUTE = "litellm_role";
      };
      environmentFiles = [ config.sops.secrets."services/litellm/env".path ];
      extraOptions = [
        "--memory=2g"
        "--add-host=host.containers.internal:host-gateway"
      ];
      cmd = [
        "--config"
        "/app/config.yaml"
      ];
    };
  };

  services.authelia.instances."raclette".settings = {
    identity_providers.oidc.authorization_policies.litellm = {
      default_policy = "deny";
      rules = [
        {
          policy = "one_factor";
          subject = "group:admins";
        }
      ];
    };

    access_control.rules = [
      {
        domain = "litellm.${globals.domain}";
        resources = [ "^/ui(?:/.*)?(?:\\?.*)?$" ];
        policy = "one_factor";
        subject = "group:admins";
      }
    ];

    identity_providers.oidc.cors.allowed_origins = [
      "https://litellm.${globals.domain}"
    ];

  };

  systemd.services."podman-litellm" = {
    after = [
      "postgresql.service"
    ];
    requires = [
      "postgresql.service"
    ];
  };

}
