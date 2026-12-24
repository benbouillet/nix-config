{
  username,
  config,
  inputs,
  pkgs,
  ...
}:
let
  personal_repo = "benbouillet";
  image = pkgs.fetchurl {
    name = "ubuntu-26.04-server-cloudimg-amd64.img";
    url = "https://cloud-images.ubuntu.com/releases/26.04/release-20261212/ubuntu-26.04-server-cloudimg-amd64.img";
    hash = "sha256-PerGNmt6s6Lwxg6WKSNi7HB+okXIpdPL3/AvWvqm8cA=";
  };
  cloudConfig = pkgs.writeText "ubuntu-desktop-user-data" ''
    #cloud-config
    groups:
      - lxd
    users:
      - name: ${username}
        gecos: ${username}
        groups: [adm, sudo, lxd]
        shell: /bin/bash
        sudo: 'ALL=(ALL) NOPASSWD:ALL'
        lock_passwd: true
        ssh_import_id:
          - gh:${personal_repo}
    ssh_pwauth: false
    disable_root: true
    package_update: true
    packages:
      - ubuntu-desktop-minimal
      - openssh-server
      - qemu-guest-agent
      - spice-vdagent
    write_files:
      - path: /etc/ssh/sshd_config.d/00-ubuntu-desktop.conf
        permissions: '0644'
        content: |
          PasswordAuthentication no
          KbdInteractiveAuthentication no
          PermitRootLogin no
          AllowUsers ${username}@192.168.246.1
      - path: /usr/local/sbin/ubuntu-desktop-configure
        permissions: '0755'
        content: |
          #!/bin/bash
          set -euo pipefail
          dconf update
          sshd -t
          systemctl restart ssh
          systemctl set-default graphical.target
          systemctl restart gdm3
      - path: /etc/gdm3/custom.conf
        permissions: '0644'
        defer: true
        content: |
          [daemon]
          AutomaticLoginEnable=True
          AutomaticLogin=${username}
      - path: /etc/dconf/profile/user
        permissions: '0644'
        defer: true
        content: |
          user-db:user
          system-db:local
      - path: /etc/dconf/db/local.d/00-ubuntu-desktop-vm
        permissions: '0644'
        defer: true
        content: |
          [org/gnome/desktop/screensaver]
          lock-enabled=false

          [org/gnome/desktop/lockdown]
          disable-lock-screen=true

          [org/gnome/desktop/session]
          idle-delay=uint32 0

          [org/gnome/settings-daemon/plugins/power]
          sleep-inactive-ac-type='nothing'
          sleep-inactive-battery-type='nothing'
      - path: /etc/dconf/db/local.d/locks/00-ubuntu-desktop-vm
        permissions: '0644'
        defer: true
        content: |
          /org/gnome/desktop/screensaver/lock-enabled
          /org/gnome/desktop/lockdown/disable-lock-screen
          /org/gnome/desktop/session/idle-delay
          /org/gnome/settings-daemon/plugins/power/sleep-inactive-ac-type
          /org/gnome/settings-daemon/plugins/power/sleep-inactive-battery-type
    runcmd:
      - [/usr/local/sbin/ubuntu-desktop-configure]
  '';
  metaData = pkgs.writeText "ubuntu-desktop-meta-data" ''
    instance-id: ubuntu-desktop-20261224
    local-hostname: ubuntu-desktop
  '';
  seed = pkgs.runCommand "ubuntu-desktop-seed.iso" { nativeBuildInputs = [ pkgs.cloud-utils ]; } ''
    cloud-localds -v "$out" ${cloudConfig} ${metaData}
  '';
  networkDefinition = inputs.NixVirt.lib.network.writeXML {
    name = "ubuntu-desktop";
    uuid = "30c2e859-ef55-48c4-95ad-26451ecf7e10";
    forward.mode = "nat";
    bridge = {
      name = "virbr-ubd0";
      stp = true;
      delay = 0;
    };
    ip = {
      address = "192.168.246.1";
      netmask = "255.255.255.0";
      dhcp = {
        range = {
          start = "192.168.246.100";
          end = "192.168.246.200";
        };
        host = {
          mac = "52:54:00:26:04:01";
          name = "ubuntu-desktop";
          ip = "192.168.246.10";
        };
      };
    };
  };
  diskOwner = if config.virtualisation.libvirtd.qemu.runAsRoot then "root" else "qemu-libvirtd";
  createDisk = pkgs.writeShellScript "create-ubuntu-desktop-disk" ''
    set -euo pipefail
    dir=/var/lib/libvirt/images/ubuntu-desktop
    disk="$dir/root.qcow2"
    install -d -o ${diskOwner} -g ${diskOwner} -m 0750 "$dir"
    if [[ ! -e "$disk" && ! -L "$disk" ]]; then
      temp="$dir/.root.qcow2.$$"
      trap 'rm -f "$temp"' EXIT
      ${pkgs.qemu-utils}/bin/qemu-img convert -f qcow2 -O qcow2 -S 4k ${image} "$temp"
      ${pkgs.qemu-utils}/bin/qemu-img resize "$temp" 40G
      chown ${diskOwner}:${diskOwner} "$temp"
      chmod 0600 "$temp"
      if ln "$temp" "$disk"; then
        rm "$temp"
      fi
    fi
    if [[ ! -f "$disk" || -L "$disk" ]]; then
      echo "Guest disk path is not a regular file: $disk" >&2
      exit 1
    fi
  '';
  ensureNetwork = pkgs.writeShellScript "ensure-ubuntu-desktop-network" ''
    set -euo pipefail
    ${pkgs.libvirt}/bin/virsh -c qemu:///system net-define ${networkDefinition}
    ${pkgs.libvirt}/bin/virsh -c qemu:///system net-autostart ubuntu-desktop
    ${pkgs.libvirt}/bin/virsh -c qemu:///system net-start ubuntu-desktop || \
      ${pkgs.libvirt}/bin/virsh -c qemu:///system net-info ubuntu-desktop | ${pkgs.gnugrep}/bin/grep -q 'Active:.*yes'
  '';
  domainTemplate = inputs.NixVirt.lib.domain.templates.linux {
    name = "ubuntu-desktop";
    uuid = "ec6588be-5a6f-48f4-a5c6-f2d3441c2604";
    vcpu.count = 2;
    storage_vol = "/var/lib/libvirt/images/ubuntu-desktop/root.qcow2";
    install_vol = "${seed}";
    net_iface_mac = "52:54:00:26:04:01";
    virtio_video = null;
  };
  domainDefinition = inputs.NixVirt.lib.domain.writeXML (
    pkgs.lib.recursiveUpdate domainTemplate {
      os.boot = [
        { dev = "hd"; }
        { dev = "cdrom"; }
      ];
      devices = {
        emulator = "${config.virtualisation.libvirtd.qemu.package}/bin/qemu-system-x86_64";
        interface = {
          type = "network";
          source = {
            bridge = null;
            network = "ubuntu-desktop";
          };
        };
      };
    }
  );
in
{
  imports = [ inputs.NixVirt.nixosModules.default ];

  systemd.services = {
    ubuntu-desktop-disk = {
      description = "Create the Ubuntu desktop VM disk once";
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = createDisk;
        RemainAfterExit = true;
      };
    };
    ubuntu-desktop-network = {
      description = "Ensure the Ubuntu desktop VM NAT network exists";
      wantedBy = [ "multi-user.target" ];
      requires = [ "libvirtd.service" ];
      after = [ "libvirtd.service" ];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = ensureNetwork;
        RemainAfterExit = true;
      };
    };
    nixvirt = {
      requires = [
        "ubuntu-desktop-disk.service"
        "ubuntu-desktop-network.service"
      ];
      after = [
        "ubuntu-desktop-disk.service"
        "ubuntu-desktop-network.service"
      ];
    };
  };

  virtualisation.libvirt = {
    enable = true;
    connections."qemu:///system".domains = [
      {
        definition = domainDefinition;
        restart = false;
      }
    ];
  };

  networking.hosts."192.168.246.10" = [ "ubuntu-desktop" ];
  networking.firewall.interfaces."virbr-ubd0" = {
    allowedTCPPorts = [ 53 ];
    allowedUDPPorts = [
      53
      67
    ];
  };
}
