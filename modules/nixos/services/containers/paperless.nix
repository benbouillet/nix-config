{
  lib,
  config,
  globals,
  ...
}:
{
  sops.secrets."services/paperless/env" = {
    mode = "0400";
    owner = "root";
    group = "root";
  };

  systemd.tmpfiles.rules = lib.mkAfter [
    "d ${globals.zfs.services.apps.mountPoint}/paperless 2770 1000 1000 - -"
  ];

  services = {
    postgresql = {
      enable = lib.mkForce true;
      ensureDatabases = lib.mkAfter [
        "paperless"
      ];
      ensureUsers = lib.mkAfter [
        {
          name = "paperless";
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

  services.authelia.instances."raclette".settings.identity_providers.oidc.authorization_policies.paperless =
    {
      default_policy = "deny";
      rules = [
        {
          policy = "one_factor";
          subject = "group:paperless-admins";
        }
        {
          policy = "one_factor";
          subject = "group:paperless";
        }
      ];
    };

  virtualisation.oci-containers.containers = {
    "paperless" = {
      image = "ghcr.io/paperless-ngx/paperless-ngx:3.6.3@sha256:51992fd0d2b070a52c55b389025ee13d80991f05828f3c07b360e15d6a58b517";
      networks = [ "podman" ];
      ports = [
        "${globals.hosts.chewie.tailscale}:${toString globals.ports.paperless}:8000"
      ];
      volumes = [
        "${globals.zfs.services.apps.mountPoint}/paperless:/usr/src/paperless/data:rw"
        "${globals.zfs.data.paperless.mountPoint}:/usr/src/paperless/media:rw"
        "paperless-consume:/usr/src/paperless/consume:rw"
      ];
      environment = {
        PAPERLESS_REDIS_PREFIX = "paperless";
        PAPERLESS_DBHOST = "database";
        PAPERLESS_DBPORT = toString globals.ports.postgres;
        PAPERLESS_DBENGINE = "postgresql";
        PAPERLESS_DBUSER = "paperless";
        PAPERLESS_URL = "https://paperless.${globals.domain}";
        PAPERLESS_ACCOUNT_ALLOW_SIGNUPS = "false";
        PAPERLESS_APPS = "allauth.socialaccount.providers.openid_connect";
        PAPERLESS_SOCIALACCOUNT_ALLOW_SIGNUPS = "true";
        PAPERLESS_SOCIAL_AUTO_SIGNUP = "true";
        PAPERLESS_SOCIAL_ACCOUNT_SYNC_SUPERUSER_GROUP = "paperless-admins";
        PAPERLESS_SOCIAL_ACCOUNT_SYNC_STAFF_GROUP = "paperless-admins";
        PAPERLESS_DISABLE_REGULAR_LOGIN = "true";
        PAPERLESS_REDIRECT_LOGIN_TO_SSO = "true";
        PAPERLESS_OCR_LANGUAGE = "fra+eng";
        PAPERLESS_AI_ENABLED = "true";
        PAPERLESS_AI_LLM_BACKEND = "openai-like";
        PAPERLESS_AI_LLM_MODEL = "muse-glimmer:1.5-basalt";
        PAPERLESS_AI_LLM_ENDPOINT = "http://litellm:4000/v1";
        PAPERLESS_AI_LLM_OUTPUT_LANGUAGE = "fra+eng";
        PAPERLESS_AI_LLM_EMBEDDING_BACKEND = "openai-like";
        PAPERLESS_AI_LLM_EMBEDDING_MODEL = "embeddinggemma-2";
        PAPERLESS_AI_LLM_EMBEDDING_ENDPOINT = "http://litellm:4000/v1";
        PAPERLESS_AI_LLM_EMBEDDING_CHUNK_SIZE = "1024";
      };
      environmentFiles = [ config.sops.secrets."services/paperless/env".path ];
      extraOptions = [
        "--memory=6144m"
        "--pids-limit=64"
        "--add-host=database:host-gateway"
      ];
    };
  };

  systemd.services."podman-paperless" = {
    after = [
      "postgresql.service"
      "redis-raclette.service"
      "podman-litellm.service"
    ];
    requires = [
      "postgresql.service"
      "redis-raclette.service"
      "podman-litellm.service"
    ];
  };

}
