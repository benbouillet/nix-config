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

  sops.secrets."services/paperless-ai/env" = {
    mode = "0400";
    owner = "root";
    group = "root";
  };

  systemd.tmpfiles.rules = lib.mkAfter [
    "d ${globals.zfs.services.apps.mountPoint}/paperless 2770 1000 1000 - -"
    "d ${globals.zfs.services.apps.mountPoint}/paperless-ai 0750 root root - -"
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
        PAPERLESS_ALLOWED_HOSTS = "paperless";
        PAPERLESS_ACCOUNT_ALLOW_SIGNUPS = "false";
        PAPERLESS_APPS = "allauth.socialaccount.providers.openid_connect";
        PAPERLESS_SOCIALACCOUNT_ALLOW_SIGNUPS = "true";
        PAPERLESS_SOCIAL_AUTO_SIGNUP = "true";
        PAPERLESS_SOCIAL_ACCOUNT_SYNC_SUPERUSER_GROUP = "paperless-admins";
        PAPERLESS_SOCIAL_ACCOUNT_SYNC_STAFF_GROUP = "paperless-admins";
        PAPERLESS_DISABLE_REGULAR_LOGIN = "true";
        PAPERLESS_REDIRECT_LOGIN_TO_SSO = "true";
        PAPERLESS_OCR_LANGUAGE = "fra+eng";
        PAPERLESS_AI_ENABLED = "false";
      };
      environmentFiles = [ config.sops.secrets."services/paperless/env".path ];
      extraOptions = [
        "--memory=6144m"
        "--pids-limit=64"
        "--add-host=database:host-gateway"
      ];
    };

    "paperless-ai" = {
      image = "ghcr.io/clusterzx/paperless-ai:4.13.2@sha256:db38d1e123eb9d7996f22314ea61cb0361405113ce6be7e0702cb960d06b08eb";
      networks = [ "podman" ];
      ports = [
        "${globals.hosts.chewie.tailscale}:${toString globals.ports.paperless-ai}:3000"
      ];
      volumes = [
        "${globals.zfs.services.apps.mountPoint}/paperless-ai:/app/data:rw"
      ];
      environment = {
        PAPERLESS_AI_URL = "https://paperless-ai.${globals.domain}";
        PAPERLESS_API_URL = "http://paperless:8000";
        PAPERLESS_PUBLIC_URL = "https://paperless.${globals.domain}";
        AI_PROVIDER = "custom";
        CUSTOM_BASE_URL = "http://litellm:4000/v1";
        CUSTOM_MODEL = "muse-glimmer:1.5-basalt";
        DISABLE_AUTOMATIC_PROCESSING = "no";
        SCAN_INTERVAL = "0 */6 * * *";
        ADD_AI_PROCESSED_TAG = "yes";
        AI_PROCESSED_TAG_NAME = "ai-processed";
        PROCESS_PREDEFINED_DOCUMENTS = "no";
        ACTIVATE_TAGGING = "yes";
        ACTIVATE_CORRESPONDENTS = "yes";
        OVERWRITE_CORRESPONDENT = "yes";
        ACTIVATE_DOCUMENT_TYPE = "yes";
        ACTIVATE_TITLE = "yes";
        ACTIVATE_DOCUMENT_DATE = "yes";
        ACTIVATE_CALENDAR = "no";
        ACTIVATE_CUSTOM_FIELDS = "no";
        USE_EXISTING_DATA = "yes";
        RESTRICT_TO_EXISTING_TAGS = "no";
        RESTRICT_TO_EXISTING_CORRESPONDENTS = "no";
        RESTRICT_TO_EXISTING_DOCUMENT_TYPES = "no";
        SHARE_CREATED_OBJECTS = "yes";
        SYSTEM_PROMPT = ''
          Classify every document using its content. Set its title, correspondent, document type, and document date when supported by evidence; never guess missing values. Write the title and document type in the language of the document. Use the exact ISO date format YYYY-MM-DD for document dates.

          Reuse an existing tag when it matches the document and is either a bilingual French-English label in exactly this format: French label|English label, with no spaces around the | separator, or an unchanged year, brand, proper noun, acronym, or word spelled identically in French and English. If no such existing tag fits, propose a new concise bilingual French-English tag in that format, preserving French accents. Do not reuse a monolingual French or English descriptive tag, create separate monolingual equivalents, rename tags, or delete existing tags.
        '';
        RAG_ENABLED = "yes";
        RAG_EMBEDDING_PROVIDER = "custom";
        RAG_EMBEDDING_MODEL = "embeddinggemma-2";
        OCR_ENABLED = "yes";
        OCR_MODE = "manual";
        OCR_WRITE_BACK = "no";
        OCR_ENGINE = "vision";
        OCR_VISION_PROVIDER = "openai";
        OCR_VISION_URL = "http://litellm:4000/v1";
        OCR_VISION_MODEL = "muse-glimmer:1.5-basalt";
        OIDC_ENABLED = "yes";
        OIDC_ISSUER = "https://auth.${globals.domain}";
        OIDC_CLIENT_ID = "paperless-ai";
        OIDC_SCOPES = "openid profile email groups";
        OIDC_GROUPS_CLAIM = "groups";
        OIDC_ALLOWED_GROUPS = "paperless-admins,paperless";
        OIDC_ADMIN_GROUPS = "paperless-admins";
        OIDC_AUTO_CREATE = "yes";
        PASSWORD_LOGIN = "false";
        TRUST_PROXY = "1";
      };
      environmentFiles = [ config.sops.secrets."services/paperless-ai/env".path ];
    };
  };

  systemd.services."podman-paperless" = {
    after = [
      "postgresql.service"
      "redis-raclette.service"
    ];
    requires = [
      "postgresql.service"
      "redis-raclette.service"
    ];
  };

  systemd.services."podman-paperless-ai" = {
    after = [
      "podman-paperless.service"
      "podman-litellm.service"
    ];
    requires = [
      "podman-paperless.service"
      "podman-litellm.service"
    ];
  };

}
