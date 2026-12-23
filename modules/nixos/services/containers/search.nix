{
  lib,
  config,
  globals,
  pkgs,
  ...
}:
let
  # server.secret_key is overridden by SEARXNG_SECRET from the sops
  # environment file; the value below is only a placeholder.
  # The container serves on 8080 (Granian), not server.port.
  searxngSettings = pkgs.writeText "searxng-settings.yml" ''
    use_default_settings:
      engines:
        keep_only:
          - duckduckgo
          - brave
          - brave.images
          - brave.videos
          - brave.news
          - wikipedia
          - wikidata

    general:
      debug: false
      instance_name: SearXNG

    search:
      safe_search: 1
      autocomplete: ""
      formats:
        - html
        - json

    server:
      bind_address: "0.0.0.0"
      port: 8080
      secret_key: "ultrasecretkey"
      limiter: false
      public_instance: false
      image_proxy: false
      base_url: "https://search.${globals.domain}/"

    outgoing:
      request_timeout: 3.0
      max_request_timeout: 5.0

    valkey:
      url: false

    engines:
      - name: duckduckgo
        timeout: 3.0
        display_error_messages: false
      - name: brave
        disabled: false
        timeout: 4.0
        display_error_messages: false
      - name: brave.images
        timeout: 3.5
      - name: brave.videos
        timeout: 3.5
      - name: brave.news
        timeout: 3.5
  '';
in
{
  sops.secrets."services/searxng/env" = {
    mode = "0400";
    owner = "root";
    group = "root";
  };

  sops.secrets."services/degoog/env" = {
    mode = "0400";
    owner = "root";
    group = "root";
  };

  systemd.tmpfiles.rules = lib.mkAfter [
    "d ${globals.zfs.services.apps.mountPoint}/searxng 0755 977 977 - -"
    "d /var/lib/degoog 0755 1000 1000 -"
  ];

  virtualisation.oci-containers.containers = {
    "searxng" = {
      image = "docker.io/searxng/searxng:2026.12.23-bb5d8579f@sha256:0ec4fa73701ebc522f00a0158e35effe05784d5e2195a000809bf18bc3d77b1a";
      networks = [ "podman" ];
      ports = [
        "${globals.hosts.chewie.tailscale}:${toString globals.ports.searxng}:8080"
      ];
      volumes = [
        "${searxngSettings}:/etc/searxng/settings.yml:ro"
        "${globals.zfs.services.apps.mountPoint}/searxng:/var/cache/searxng"
      ];
      extraOptions = [
        "--memory=1g"
        "--memory-swap=2g"
        "--pids-limit=256"
      ];
      environmentFiles = [
        config.sops.secrets."services/searxng/env".path
      ];
    };

    "mcp-searxng" = {
      image = "docker.io/isokoliuk/mcp-searxng:2.15.0@sha256:9f56c367369f23de8261293f6443c1b1cd00f62d6c7254ba8a3d3dc4cc82d815";
      dependsOn = [ "searxng" ];
      networks = [ "podman" ];
      ports = [
        "${globals.hosts.chewie.tailscale}:${toString globals.ports.searxng-mcp}:3000"
      ];
      extraOptions = [
        "--memory=256m"
        "--memory-swap=512m"
        "--pids-limit=64"
      ];
      environment = {
        SEARXNG_URL = "http://searxng:8080";
        MCP_HTTP_PORT = "3000";
        MCP_HTTP_HOST = "0.0.0.0";
        MCP_HTTP_TRUST_PROXY = "1";
        MCP_HTTP_ALLOWED_HOSTS = "search.${globals.domain}";
        MCP_HTTP_ALLOWED_ORIGINS = "https://search.${globals.domain}";
        SEARXNG_MAX_RESULTS = "10";
      };
    };

    "degoog" = {
      image = "ghcr.io/degoog-org/degoog:1.3.0@sha256:1193ce6158f8ae6f83051af7cdd016dd2d2c4e26f82d8444b25e1ce7f4eb45a0";
      networks = [ "podman" ];
      ports = [
        "${globals.hosts.chewie.tailscale}:${toString globals.ports.degoog}:4444"
      ];
      volumes = [
        "/var/lib/degoog:/app/data"
      ];
      extraOptions = [
        "--memory=1g"
        "--memory-swap=2g"
        "--pids-limit=256"
        "--add-host=host.containers.internal:host-gateway"
      ];
      environment = {
        DEGOOG_PUBLIC_INSTANCE = "true";
        DEGOOG_DISTRUST_PROXY = "0";
        DEGOOG_VALKEY_URL = "redis://host.containers.internal:${toString globals.ports.redis}";
        PUID = "1000";
        PGID = "1000";
      };
      environmentFiles = [
        config.sops.secrets."services/degoog/env".path
      ];
    };

    "degoog-mcp" = {
      image = "ghcr.io/degoog-org/mcp:0.5.0@sha256:c178e3281fbe566cc1af990b0478469036bc9741f0837a819ef835f390ef4d0c";
      dependsOn = [ "degoog" ];
      networks = [ "podman" ];
      ports = [
        "${globals.hosts.chewie.tailscale}:${toString globals.ports.degoog-mcp}:4443"
      ];
      extraOptions = [
        "--memory=256m"
        "--memory-swap=512m"
        "--pids-limit=64"
      ];
      environment = {
        DEGOOG_MCP_DEGOOG_URL = "http://degoog:4444";
        DEGOOG_MCP_MAX_RESULTS = "10";
        DEGOOG_MCP_SEARCH_TEXT = "results";
      };
    };
  };

  systemd.services."podman-degoog" = {
    after = [
      "postgresql.service"
      "redis-raclette.service"
    ];
  };
}
