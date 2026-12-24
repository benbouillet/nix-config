{
  globals,
  pkgs,
  ...
}:
let
  homerConfig = pkgs.writeText "homer-config.yml" ''
    title: "Home"
    subtitle: "Dashboard"
    header: true
    navbar: true
    footer: false
    columns: "3"
    connectivityCheck: true

    defaults:
      layout: columns
      colorTheme: auto
      iconWidth: auto

    services:
      - name: "Media"
        icon: "fas fa-play"
        items:
          - name: "Jellyfin"
            icon: "fas fa-film"
            url: "https://jellyfin.${globals.domain}"
          - name: "Seerr"
            icon: "fas fa-video"
            url: "https://seerr.${globals.domain}"

      - name: "Photos & Files"
        icon: "fas fa-images"
        items:
          - name: "Immich"
            icon: "fas fa-image"
            url: "https://images.${globals.domain}"
          - name: "Paperless"
            icon: "fas fa-file-alt"
            url: "https://paperless.${globals.domain}"
          - name: "Seafile"
            icon: "fas fa-cloud"
            url: "https://seafile.${globals.domain}"

      - name: "Home"
        icon: "fas fa-home"
        items:
          - name: "Mealie"
            icon: "fas fa-utensils"
            url: "https://mealie.${globals.domain}"
          - name: "Open WebUI"
            icon: "fas fa-comments"
            url: "https://chat.${globals.domain}"
          - name: "Vaultwarden"
            icon: "fas fa-lock"
            url: "https://vault.${globals.domain}"

      - name: "Search"
        icon: "fas fa-search"
        items:
          - name: "Vane"
            icon: "fas fa-search"
            url: "https://vane.${globals.domain}"
          - name: "SearXNG"
            icon: "fas fa-search-plus"
            url: "https://search.${globals.domain}"
          - name: "Degoog"
            icon: "fas fa-shield-alt"
            url: "https://degoog.${globals.domain}"

      - name: "Tools"
        icon: "fas fa-tools"
        items:
          - name: "Linkding"
            icon: "fas fa-link"
            url: "https://links.${globals.domain}"
          - name: "Foundry VTT"
            icon: "fas fa-dice"
            url: "https://dnd.${globals.domain}"
          - name: "Excalidraw"
            icon: "fas fa-drawing-compass"
            url: "https://draw.${globals.domain}"
          - name: "BentoPDF"
            icon: "fas fa-file-pdf"
            url: "https://pdf.${globals.domain}"
  '';
in
{
  # No persistent state: the only config is the read-only Nix-generated
  # file below, so no impermanence entry is needed.
  virtualisation.oci-containers.containers = {
    "homer" = {
      image = "docker.io/b4bz/homer:v26.12.3@sha256:8dfb24308e962e3fd0321d971103651263210ee591c85945bc05a9c755f65e92";
      ports = [
        "${globals.hosts.chewie.tailscale}:${toString globals.ports.homer}:8080"
      ];
      volumes = [
        "${homerConfig}:/www/assets/config.yml:ro"
      ];
      environment = {
        INIT_ASSETS = "0";
      };
      extraOptions = [
        "--memory=256m"
        "--pids-limit=32"
      ];
    };
  };

  services.authelia.instances."raclette".settings = {
    access_control.rules = [
      {
        domain = "home.${globals.domain}";
        policy = "one_factor";
        subject = "group:landing-page";
      }
    ];
  };
}
