{
  config,
  lib,
  globals,
  ...
}:
{
  sops.secrets."services/vane/env" = {
    mode = "0400";
    owner = "root";
    group = "root";
  };

  systemd.tmpfiles.rules = lib.mkAfter [
    "d ${globals.zfs.services.apps.mountPoint}/vane 0755 0 0 - -"
  ];

  virtualisation.oci-containers.containers = {
    "vane" = {
      image = "docker.io/itzcrazykns1337/vane:slim-v1.12.2@sha256:0111e0ea460b2edb2bdc777699cdfe20e8bba62caf96f074f1193367b115bc71";
      ports = [
        "${globals.hosts.chewie.tailscale}:${toString globals.ports.vane}:3000"
      ];
      volumes = [
        "${globals.zfs.services.apps.mountPoint}/vane:/home/vane/data"
      ];
      extraOptions = [
        "--memory=2g"
        "--memory-swap=3g"
        "--pids-limit=256"
      ];
      environment = {
        OPENAI_BASE_URL = "http://${globals.hosts.chewie.tailscale}:${toString globals.ports.litellm}/v1";
      };
      environmentFiles = [ config.sops.secrets."services/vane/env".path ];
    };
  };

  services.authelia.instances."raclette".settings = {
    access_control.rules = [
      {
        domain = "vane.${globals.domain}";
        policy = "one_factor";
        subject = "group:vane";
      }
    ];
  };
}
