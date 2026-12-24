{ globals, lib, ... }:
let
  ntfyAllowedCidrs = [
    globals.lanCidr
    globals.tailnetCidr
  ];
in
{
  services.caddy.virtualHosts."*.${globals.domain}".extraConfig = lib.mkAfter ''
    # From modules/nixos/observability/prometheus.nix

    @prometheus host prometheus.${globals.domain}
    handle @prometheus {
      handle {
        forward_auth http://chewie.tailscale:${toString globals.ports.authelia} {
          uri /api/authz/forward-auth
          copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
        }
        reverse_proxy localhost:${toString globals.ports.prometheus}
      }
    }

    @alertmanager host alerts.${globals.domain}
    handle @alertmanager {
      handle {
        forward_auth http://chewie.tailscale:${toString globals.ports.authelia} {
          uri /api/authz/forward-auth
          copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
        }
        reverse_proxy localhost:${toString globals.ports.prometheus-alertmanager}
      }
    }

    # From modules/nixos/services/ai.nix

    @ai host ai.${globals.domain}
    handle @ai {
      @ai_api_internal {
        path /v1/*
        remote_ip ${globals.tailnetCidr}
      }
      handle @ai_api_internal {
        reverse_proxy chewie.tailscale:${toString globals.ports.llama-swap}
      }

      @ai_api path /v1/*
      handle @ai_api {
        respond "Forbidden" 403
      }

      handle {
        forward_auth http://chewie.tailscale:${toString globals.ports.authelia} {
          uri /api/authz/forward-auth
          copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
        }
        reverse_proxy chewie.tailscale:${toString globals.ports.llama-swap}
      }
    }

    # From modules/nixos/observability/grafana.nix

    @grafana host grafana.${globals.domain}
    handle @grafana {
      reverse_proxy localhost:${toString globals.ports.grafana}
    }

    # From modules/nixos/services/vaultwarden.nix

    @vault host vault.${globals.domain}
    handle @vault {
       reverse_proxy chewie.tailscale:${toString globals.ports.vaultwarden}
    }

    # From modules/nixos/services/radicale.nix

    @contacts host contacts.${globals.domain}
    handle @contacts {
      reverse_proxy chewie.tailscale:${toString globals.ports.radicale}
    }

    # From modules/nixos/services/immich.nix

    @images host images.${globals.domain}

    # API + machine endpoints: NO forward_auth (mobile needs these)
    @immich_api {
      host images.${globals.domain}
      path /api/* /.well-known/immich
    }

    handle @immich_api {
      reverse_proxy chewie.tailscale:${toString globals.ports.immich}
    }

    # Everything else (web UI): protect with Authelia
    handle @images {
      forward_auth http://chewie.tailscale:${toString globals.ports.authelia} {
        uri /api/authz/forward-auth
        copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
      }
      reverse_proxy chewie.tailscale:${toString globals.ports.immich}
    }

    # From modules/nixos/services/ntfy.nix

    @ntfy host ntfy.${globals.domain}
    @ntfy_allowed remote_ip ${lib.concatStringsSep " " ntfyAllowedCidrs}
    handle @ntfy {
      @ntfy_homelab_internal {
        path /homelab*
        remote_ip ${globals.tailnetCidr} 127.0.0.1
      }
      handle @ntfy_homelab_internal {
        reverse_proxy localhost:${toString globals.ports.ntfy}
      }

      @ntfy_homelab path /homelab*
      handle @ntfy_homelab {
        respond "Forbidden" 403
      }

      handle @ntfy_allowed {
        handle {
          forward_auth http://chewie.tailscale:${toString globals.ports.authelia} {
            uri /api/authz/forward-auth
            copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
          }
          reverse_proxy localhost:${toString globals.ports.ntfy}
        }
      }

      handle {
        respond "Forbidden" 403
      }
    }

    # From modules/nixos/services/containers/paperless.nix

    @docs host paperless.${globals.domain}
    handle @docs {
      reverse_proxy chewie.tailscale:${toString globals.ports.paperless}
    }

    # From modules/nixos/services/containers/seafile.nix

    @seafile host seafile.${globals.domain}
    handle @seafile {
      @notif path /notification*
      handle @notif {
        reverse_proxy chewie.tailscale:${toString globals.ports.seafile-notification-server}
      }

      @api path /api2/* /api/v2.1/* /seafhttp* /seafdav*
      handle @api {
        reverse_proxy chewie.tailscale:${toString globals.ports.seafile}
      }

      handle {
        forward_auth http://chewie.tailscale:${toString globals.ports.authelia} {
          uri /api/authz/forward-auth
          copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
        }

        reverse_proxy chewie.tailscale:${toString globals.ports.seafile}
      }
    }

    # From modules/nixos/services/containers/mealie.nix

    @mealie host mealie.${globals.domain}
    handle @mealie {
      reverse_proxy chewie.tailscale:${toString globals.ports.mealie}
    }

    # From modules/nixos/services/containers/search.nix

    @searxng_mcp {
      host search.${globals.domain}
      path /mcp*
    }
    handle @searxng_mcp {
      reverse_proxy chewie.tailscale:${toString globals.ports.searxng-mcp}
    }

    @searxng host search.${globals.domain}
    handle @searxng {
      reverse_proxy chewie.tailscale:${toString globals.ports.searxng}
    }

    @degoog_mcp {
      host degoog.${globals.domain}
      path /mcp*
    }
    handle @degoog_mcp {
      reverse_proxy chewie.tailscale:${toString globals.ports.degoog-mcp}
    }

    @degoog host degoog.${globals.domain}
    handle @degoog {
      reverse_proxy chewie.tailscale:${toString globals.ports.degoog}
    }

     # From modules/nixos/services/containers/vane.nix

     @vane host vane.${globals.domain}
     handle @vane {
       forward_auth http://chewie.tailscale:${toString globals.ports.authelia} {
         uri /api/authz/forward-auth
         copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
       }
       reverse_proxy chewie.tailscale:${toString globals.ports.vane}
     }

     # From modules/nixos/services/containers/linkding.nix

     @linkding host links.${globals.domain}
     handle @linkding {
        reverse_proxy chewie.tailscale:${toString globals.ports.linkding}
     }

     # From modules/nixos/services/containers/foundryvtt.nix

    @foundryvtt host dnd.${globals.domain}
    handle @foundryvtt {
       reverse_proxy chewie.tailscale:${toString globals.ports.foundryvtt}
    }

    # From modules/nixos/services/containers/arr.nix

    # Health routes
    @sonarr_ping {
      host sonarr.${globals.domain}
      path /ping
    }
    handle @sonarr_ping {
       reverse_proxy chewie.tailscale:${toString globals.ports.sonarr}
    }

    @radarr_ping {
      host radarr.${globals.domain}
      path /ping
    }
    handle @radarr_ping {
       reverse_proxy chewie.tailscale:${toString globals.ports.radarr}
    }

    @qbittorrent_ping {
      host qbittorrent.${globals.domain}
      path /api/v2/app/version
    }
    handle @qbittorrent_ping {
       reverse_proxy chewie.tailscale:${toString globals.ports.qbittorrent}
    }

    # App behind OIDC
    @qbittorrent host qbittorrent.${globals.domain}
    handle @qbittorrent {
         forward_auth http://chewie.tailscale:${toString globals.ports.authelia} {
        uri /api/authz/forward-auth
        copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
      }
       reverse_proxy chewie.tailscale:${toString globals.ports.qbittorrent}
    }

    @nzbget host nzbget.${globals.domain}
    handle @nzbget {
       forward_auth http://chewie.tailscale:${toString globals.ports.authelia} {
        uri /api/authz/forward-auth
        copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
      }
       reverse_proxy chewie.tailscale:${toString globals.ports.nzbget}
    }

    @bazarr host bazarr.${globals.domain}
    handle @bazarr {
       forward_auth http://chewie.tailscale:${toString globals.ports.authelia} {
        uri /api/authz/forward-auth
        copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
      }
       reverse_proxy chewie.tailscale:${toString globals.ports.bazarr}
    }

    @prowlarr host prowlarr.${globals.domain}
    handle @prowlarr {
          forward_auth http://chewie.tailscale:${toString globals.ports.authelia} {
        uri /api/authz/forward-auth
        copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
      }
       reverse_proxy chewie.tailscale:${toString globals.ports.prowlarr}
    }

    @radarr host radarr.${globals.domain}
    handle @radarr {
         forward_auth http://chewie.tailscale:${toString globals.ports.authelia} {
        uri /api/authz/forward-auth
        copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
      }
       reverse_proxy chewie.tailscale:${toString globals.ports.radarr}
    }

    @sonarr host sonarr.${globals.domain}
    handle @sonarr {
        forward_auth http://chewie.tailscale:${toString globals.ports.authelia} {
        uri /api/authz/forward-auth
        copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
      }
       reverse_proxy chewie.tailscale:${toString globals.ports.sonarr}
    }

    # Available on tailnet
    @seerr host seerr.${globals.domain}
    handle @seerr {
       reverse_proxy chewie.tailscale:${toString globals.ports.seerr}
    }

    @jellyfin host jellyfin.${globals.domain}
    handle @jellyfin {
       reverse_proxy chewie.tailscale:${toString globals.ports.jellyfin}
    }

     # From modules/nixos/services/containers/lubelogger.nix

    @lubelogger host lubelogger.${globals.domain}
    handle @lubelogger {
       reverse_proxy chewie.tailscale:${toString globals.ports.lubelogger}
    }

    # From modules/nixos/services/containers/bentopdf.nix
    @bentopdf host pdf.${globals.domain}
    handle @bentopdf {
       forward_auth http://chewie.tailscale:${toString globals.ports.authelia} {
        uri /api/authz/forward-auth
        copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
      }
       reverse_proxy chewie.tailscale:${toString globals.ports.bentopdf}
    }

    @openwebui host chat.${globals.domain}
    handle @openwebui {
      @openwebui_tailnet remote_ip ${globals.tailnetCidr}
      handle @openwebui_tailnet {
        forward_auth http://chewie.tailscale:${toString globals.ports.authelia} {
          uri /api/authz/forward-auth
          copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
        }
        reverse_proxy chewie.tailscale:${toString globals.ports."open-webui"}
      }
      handle {
        respond "Forbidden" 403
      }
    }

    @excalidraw host draw.${globals.domain}
    handle @excalidraw {
       forward_auth http://chewie.tailscale:${toString globals.ports.authelia} {
         uri /api/authz/forward-auth
         copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
       }
       reverse_proxy chewie.tailscale:${toString globals.ports.excalidraw}
    }

    # From modules/nixos/services/containers/homer.nix

    @homer host home.${globals.domain}
    handle @homer {
       forward_auth http://chewie.tailscale:${toString globals.ports.authelia} {
         uri /api/authz/forward-auth
         copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
       }
       reverse_proxy chewie.tailscale:${toString globals.ports.homer}
    }

    # From modules/nixos/services/authentication.nix
    @auth host auth.${globals.domain}
    handle @auth {
     reverse_proxy chewie.tailscale:${toString globals.ports.authelia}
    }

    @turing host turing.${globals.domain}
    handle @turing {
      reverse_proxy https://${globals.hosts.turing-admin.lan} {
        transport http {
          tls_insecure_skip_verify
        }
      }
    }

    # From modules/nixos/services/containers/litellm.nix

    @litellm_ui {
      host litellm.${globals.domain}
      path /ui /ui/*
    }
    handle @litellm_ui {
       forward_auth http://chewie.tailscale:${toString globals.ports.authelia} {
        uri /api/authz/forward-auth
        copy_headers Remote-User Remote-Groups Remote-Name Remote-Email
      }
       reverse_proxy chewie.tailscale:${toString globals.ports.litellm}
    }

    @litellm host litellm.${globals.domain}
    handle @litellm {
       reverse_proxy chewie.tailscale:${toString globals.ports.litellm}
    }
  '';
}
