{
  username,
  inputs,
  pkgs,
  ...
}:
let
  tailmux = import ../../packages/tailmux.nix { inherit pkgs; };
  tailmuxDesktop = import ../../packages/tailmux-desktop.nix { inherit pkgs; };
  tailmuxConfig = pkgs.writeText "tailmux-config.json" ''
    {
      "tailnets": [{ "name": "main" }],
      "http": "127.0.0.1:1056",
      "tun": { "enabled": true },
      "updates": { "check": false, "auto": false }
    }
  '';
in
{
  nixpkgs.config.permittedInsecurePackages = [
    "electron-39.8.10"
  ];

  programs = {
    nix-ld.enable = true;
    thunar = {
      enable = true;
      plugins = [
        pkgs.thunar-archive-plugin
        pkgs.thunar-volman
      ];
    };
  };

  environment.systemPackages = with pkgs; [
    bat
    dig
    tmux
    eza
    file-roller
    htop
    jq
    ripgrep
    tree
    unzip
    dive
    jless
    jq
    yq-go
    tldr
    wtype
    wl-clipboard
    brightnessctl
    networkmanagerapplet
    usbutils
    sops
    age
    nvd
    tailmux
    tailmuxDesktop
  ];
  environment.sessionVariables.TAILMUX_CONFIG = "/home/${username}/.config/tailmux/config.json";

  networking = {
    networkmanager = {
      enable = true;
      # Use systemd-resolved as the DNS backend for per-link split DNS.
      dns = "systemd-resolved";
    };
    useDHCP = false;
  };

  services.resolved = {
    enable = true;
    settings.Resolve = {
      DNSSEC = "false"; # Tailmux MagicDNS doesn't support DNSSEC
      Domains = [ "~." ];
      FallbackDNS = "8.8.8.8 8.8.4.4";
    };
  };

  systemd = {
    network = {
      enable = true;
      wait-online.enable = false;
    };

    services.tailmux = {
      description = "Tailmux tailnet router";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [
        "network-online.target"
        "systemd-resolved.service"
      ];
      path = [
        pkgs.iproute2
        pkgs.systemd
      ];
      preStart = ''
        ${pkgs.coreutils}/bin/install -d -o ${username} -g users -m 0700 /home/${username}/.config/tailmux
        if [ ! -e /home/${username}/.config/tailmux/config.json ]; then
          ${pkgs.coreutils}/bin/install -o ${username} -g users -m 0600 ${tailmuxConfig} /home/${username}/.config/tailmux/config.json
        fi
      '';
      serviceConfig = {
        Type = "simple";
        ExecStart = "${tailmux}/bin/tailmux up -config /home/${username}/.config/tailmux/config.json -state-dir /var/lib/tailmux/state";
        Restart = "always";
        RestartSec = 3;
        StateDirectory = "tailmux";
        StateDirectoryMode = "0700";
      };
    };

    user.services.tailmux-desktop = {
      description = "Tailmux tray";
      after = [ "graphical-session.target" ];
      wantedBy = [ "graphical-session.target" ];
      partOf = [ "graphical-session.target" ];
      environment = {
        TAILMUX_API = "http://127.0.0.1:1056";
        TAILMUX_CONFIG = "/home/${username}/.config/tailmux/config.json";
      };
      serviceConfig = {
        ExecStart = "${tailmuxDesktop}/bin/tailmux-desktop";
        Restart = "on-failure";
        RestartSec = 3;
      };
    };
  };

  boot = {
    plymouth.enable = true;
  };

  fonts = {
    fontconfig = {
      enable = true;
      defaultFonts = {
        monospace = [ "FiraCode" ];
        sansSerif = [ "Roboto" ];
        serif = [ "Roboto Serif" ];
      };
    };
    enableDefaultPackages = true;
    packages = with pkgs; [
      nerd-fonts.fira-code
      roboto
      roboto-serif
      noto-fonts-monochrome-emoji
    ];
  };

  environment.pathsToLink = [
    "/share/zsh"
    "/share/xdg-desktop-portal"
    "/share/applications"
  ];

  programs.gnupg.agent = {
    enable = true;
    settings = {
      default-cache-ttl = 2160000;
    };
  };

  ### AUDIO ###
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    wireplumber.enable = true;
  };

  # Thunar media & trash management
  services.gvfs.enable = true;
  services.tumbler.enable = true;

  ### BLUETOOTH ###
  hardware.bluetooth.enable = true;
  hardware.bluetooth.powerOnBoot = true;
  services.blueman.enable = true;

  ### SECRETS MANAGEMENT ###
  imports = [ inputs.sops-nix.nixosModules.sops ];
  sops = {
    age.keyFile = "/home/${username}/.config/sops/age/keys.txt";
  };

  ### KEYRING ###
  services.gnome = {
    gnome-keyring.enable = true;
    gcr-ssh-agent.enable = false;
  };
  security.pam.services = {
    login.enableGnomeKeyring = true;
    greetd.enableGnomeKeyring = true;
    hyprland.enableGnomeKeyring = true;
  };

}
