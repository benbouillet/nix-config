{
  lib,
  pkgs,
  config,
  globals,
  ...
}:
{
  sops.secrets."authelia/identityValidationJwtSecret" = {
    owner = globals.users.authelia.name;
    group = globals.groups.authentication.name;
    mode = "0400";
  };
  sops.secrets."authelia/sessionSecret" = {
    owner = globals.users.authelia.name;
    group = globals.groups.authentication.name;
    mode = "0400";
  };
  sops.secrets."authelia/storageEncryptionKey" = {
    owner = globals.users.authelia.name;
    group = globals.groups.authentication.name;
    mode = "0400";
  };
  sops.secrets."authelia/smtpPassword" = {
    owner = globals.users.authelia.name;
    group = globals.groups.authentication.name;
    mode = "0400";
  };
  sops.secrets."authelia/redisPassword" = {
    owner = globals.users.authelia.name;
    mode = "0400";
  };
  sops.secrets."authelia/oidcIssuerKey" = {
    owner = globals.users.authelia.name;
    group = globals.groups.oidc.name;
    mode = "0440";
  };
  sops.secrets."authelia/oidcClientSecretImmich" = {
    owner = globals.users.authelia.name;
    mode = "0400";
  };
  sops.secrets."authelia/oidcClientSecretMealie" = {
    owner = globals.users.authelia.name;
    mode = "0400";
  };
  sops.secrets."authelia/oidcClientSecretGrafana" = {
    owner = globals.users.authelia.name;
    mode = "0400";
  };
  sops.secrets."authelia/oidcClientSecretOpenWebUI" = {
    owner = globals.users.authelia.name;
    mode = "0400";
  };
  sops.secrets."authelia/oidcClientSecretPaperless" = {
    owner = globals.users.authelia.name;
    mode = "0400";
  };
  sops.secrets."authelia/oidcClientSecretLitellm" = {
    owner = globals.users.authelia.name;
    mode = "0400";
  };
  sops.secrets."authelia/usersDatabase" = {
    owner = globals.users.authelia.name;
    group = globals.groups.authentication.name;
    mode = "0400";
  };

  users.users = {
    "${globals.users.authelia.name}" = {
      isSystemUser = true;
      createHome = false;
      uid = globals.users.authelia.UID;
      group = globals.groups.authentication.name;
    };
  };
  users.groups = {
    ${globals.groups.authentication.name} = {
      gid = globals.groups.authentication.GID;
    };
    ${globals.groups.oidc.name} = {
      gid = globals.groups.oidc.GID;
    };
  };

  services = {
    postgresql = {
      enable = lib.mkForce true;
      ensureDatabases = lib.mkAfter [
        "authelia"
      ];
      ensureUsers = lib.mkAfter [
        {
          name = globals.users.authelia.name;
          ensureDBOwnership = true;
          ensureClauses = {
            createrole = true;
            createdb = true;
            connection_limit = 5;
          };
        }
      ];
    };

    authelia.instances."raclette" = {
      enable = true;
      user = globals.users.authelia.name;
      group = globals.groups.authentication.name;
      settings = {
        server = {
          address = "tcp://${globals.hosts.chewie.tailscale}:${toString globals.ports.authelia}";
          disable_healthcheck = false;
        };

        log.level = "info";

        theme = "dark";
        default_2fa_method = "totp";

        definitions.user_attributes.litellm_role = {
          expression = "\"proxy_admin\"";
        };

        session = {
          name = "authelia_session";
          same_site = "lax";
          expiration = "2h";
          inactivity = "10m";
          remember_me = "7d";

          cookies = [
            {
              domain = globals.domain;
              authelia_url = "https://auth.${globals.domain}";
            }
          ];

          redis = {
            host = "127.0.0.1";
            port = globals.ports.redis;
          };
        };

        storage = {
          postgres = {
            address = "unix:///run/postgresql/.s.PGSQL.${toString globals.ports.postgres}";
            database = "authelia";
            schema = "public";
            username = "authelia";
          };
        };

        notifier = {
          smtp = {
            address = "smtp://smtp.protonmail.ch:587";
            username = "admin@r4clette.com";
            sender = "Raclette Admin <admin@r4clette.com>";
          };
        };

        authentication_backend.file = {
          path = config.sops.secrets."authelia/usersDatabase".path;
          password = {
            algorithm = "argon2id";
            iterations = 3;
            memory = 65536;
            parallelism = 4;
            key_length = 32;
            salt_length = 16;
          };
        };

        access_control = {
          default_policy = "deny";
          rules = [
            {
              domain = "grafana.${globals.domain}";
              policy = "one_factor";
              subject = "group:monitoring";
            }
            {
              domain = "prometheus.${globals.domain}";
              policy = "one_factor";
              subject = "group:monitoring";
            }
            {
              domain = "alerts.${globals.domain}";
              policy = "one_factor";
              subject = "group:monitoring";
            }
            {
              domain = "ai.${globals.domain}";
              policy = "one_factor";
              subject = "group:monitoring";
            }
            {
              domain = "ntfy.${globals.domain}";
              policy = "one_factor";
              subject = "group:monitoring";
            }
            {
              domain = "draw.${globals.domain}";
              policy = "one_factor";
              subject = "group:tools";
            }
          ];
        };

        identity_providers.oidc = {
          lifespans = {
            access_token = "1h";
            id_token = "1h";
            refresh_token = "720h";
          };
          authorization_policies."open-webui-bootstrap" = {
            default_policy = "deny";
            rules = [
              {
                policy = "one_factor";
                subject = "group:ai";
              }
            ];
          };
          claims_policies.open-webui = { };
          claims_policies.paperless = {
            id_token = [ "groups" ];
          };
          claims_policies.litellm = {
            custom_claims.litellm_role = { };
          };
          scopes.litellm-role.claims = [ "litellm_role" ];
          cors = {
            endpoints = [
              "authorization"
              "token"
              "revocation"
              "introspection"
              "userinfo"
            ];
            allowed_origins_from_client_redirect_uris = true;
            allowed_origins = [
              "https://grafana.${globals.domain}"
            ];
          };
        };
      };

      environmentVariables = {
        AUTHELIA_NOTIFIER_SMTP_PASSWORD_FILE = config.sops.secrets."authelia/smtpPassword".path;
        AUTHELIA_SESSION_REDIS_PASSWORD_FILE = config.sops.secrets."authelia/redisPassword".path;
      };

      secrets = {
        jwtSecretFile = config.sops.secrets."authelia/identityValidationJwtSecret".path;
        sessionSecretFile = config.sops.secrets."authelia/sessionSecret".path;
        storageEncryptionKeyFile = config.sops.secrets."authelia/storageEncryptionKey".path;
        oidcIssuerPrivateKeyFile = config.sops.secrets."authelia/oidcIssuerKey".path;
      };

      settingsFiles = [
        (pkgs.writeText "oidc-clients.yml" ''
          identity_providers:
            oidc:
              clients:
                - client_id: 'immich'
                  client_name: 'Immich'
                  client_secret: {{ secret "${config.sops.secrets."authelia/oidcClientSecretImmich".path}" }}
                  public: false
                  authorization_policy: 'one_factor'
                  consent_mode: 'implicit'
                  require_pkce: true
                  pkce_challenge_method: 'S256'
                  redirect_uris:
                    - 'https://images.${globals.domain}/auth/login'
                    - 'https://images.${globals.domain}/user-settings'
                    - 'app.immich:///oauth-callback'
                  scopes: ['openid', 'profile', 'email']
                  response_types: ['code']
                  grant_types: ['authorization_code']
                  access_token_signed_response_alg: 'none'
                  userinfo_signed_response_alg: 'none'
                  token_endpoint_auth_method: 'client_secret_post'
                - client_id: 'mealie'
                  client_name: 'Mealie'
                  client_secret: {{ secret "${config.sops.secrets."authelia/oidcClientSecretMealie".path}" }}
                  public: false
                  authorization_policy: 'one_factor'
                  consent_mode: 'implicit'
                  require_pkce: true
                  pkce_challenge_method: 'S256'
                  redirect_uris:
                    - 'https://mealie.${globals.domain}/login'
                  scopes: ['openid', 'email', 'profile', 'groups']
                  response_types: ['code']
                  grant_types: ['authorization_code']
                  access_token_signed_response_alg: 'none'
                  userinfo_signed_response_alg: 'none'
                  token_endpoint_auth_method: 'client_secret_basic'
                - client_id: 'grafana'
                  client_name: 'Grafana'
                  client_secret: {{ secret "${config.sops.secrets."authelia/oidcClientSecretGrafana".path}" }}
                  public: false
                  authorization_policy: 'one_factor'
                  consent_mode: 'implicit'
                  require_pkce: true
                  pkce_challenge_method: 'S256'
                  redirect_uris:
                    - 'https://grafana.${globals.domain}/login/generic_oauth'
                  scopes: ['openid', 'profile', 'groups', 'email']
                  response_types: ['code']
                  grant_types: ['authorization_code']
                  access_token_signed_response_alg: 'none'
                  userinfo_signed_response_alg: 'none'
                  token_endpoint_auth_method: 'client_secret_basic'
                - client_id: 'open-webui'
                  client_name: 'Open WebUI'
                  client_secret: {{ secret "${
                    config.sops.secrets."authelia/oidcClientSecretOpenWebUI".path
                  }" }}
                  public: false
                  authorization_policy: 'open-webui-bootstrap'
                  claims_policy: 'open-webui'
                  consent_mode: 'implicit'
                  require_pkce: true
                  pkce_challenge_method: 'S256'
                  redirect_uris:
                    - 'https://chat.${globals.domain}/oauth/oidc/callback'
                  scopes: ['openid', 'email', 'profile', 'groups']
                  response_types: ['code']
                  grant_types: ['authorization_code']
                  access_token_signed_response_alg: 'none'
                  userinfo_signed_response_alg: 'none'
                  token_endpoint_auth_method: 'client_secret_basic'
                - client_id: 'paperless'
                  client_name: 'Paperless'
                  client_secret: {{ secret "${
                    config.sops.secrets."authelia/oidcClientSecretPaperless".path
                  }" }}
                  public: false
                  authorization_policy: 'paperless'
                  claims_policy: 'paperless'
                  consent_mode: 'implicit'
                  require_pkce: true
                  pkce_challenge_method: 'S256'
                  redirect_uris:
                    - 'https://paperless.${globals.domain}/accounts/oidc/authelia/login/callback/'
                  scopes: ['openid', 'profile', 'email', 'groups']
                  response_types: ['code']
                  grant_types: ['authorization_code']
                  access_token_signed_response_alg: 'none'
                  userinfo_signed_response_alg: 'none'
                  token_endpoint_auth_method: 'client_secret_basic'
                - client_id: 'paperless-ai'
                  client_name: 'Paperless-AI'
                  client_secret: ""
                  public: true
                  authorization_policy: 'paperless'
                  claims_policy: 'paperless'
                  require_pkce: true
                  pkce_challenge_method: 'S256'
                  redirect_uris:
                    - 'https://paperless-ai.${globals.domain}/api/auth/oidc/callback'
                  scopes: ['openid', 'profile', 'email', 'groups']
                  response_types: ['code']
                  grant_types: ['authorization_code']
                  access_token_signed_response_alg: 'none'
                  userinfo_signed_response_alg: 'none'
                  token_endpoint_auth_method: 'none'
                - client_id: 'litellm'
                  client_name: 'LiteLLM'
                  client_secret: {{ secret "${config.sops.secrets."authelia/oidcClientSecretLitellm".path}" }}
                  public: false
                  authorization_policy: 'litellm'
                  claims_policy: 'litellm'
                  consent_mode: 'implicit'
                  require_pkce: true
                  pkce_challenge_method: 'S256'
                  redirect_uris:
                    - 'https://litellm.${globals.domain}/sso/callback'
                  scopes: ['openid', 'email', 'profile', 'litellm-role']
                  response_types: ['code']
                  grant_types: ['authorization_code']
                  access_token_signed_response_alg: 'none'
                  userinfo_signed_response_alg: 'none'
                  token_endpoint_auth_method: 'client_secret_basic'
        '')
      ];
    };
  };
}
