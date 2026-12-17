{
  pkgs,
  username,
  ...
}:
{
  virtualisation = {
    containers.enable = true;
    podman = {
      enable = true;
      dockerCompat = true;
      dockerSocket.enable = true;
      defaultNetwork.settings.dns_enabled = true; # Required for containers under podman-compose to be able to talk to each other.
    };
    libvirtd.enable = true;
  };

  services.pcscd.enable = true; # yubikey management
  services.udev.packages = with pkgs; [ libfido2 ];

  users.users.${username}.extraGroups = [
    "podman"
    "libvirtd"
    "kvm"
  ];
  networking.firewall.trustedInterfaces = [ "virbr0" ];
  programs = {
    ssh.startAgent = true;
    virt-manager.enable = true;
  };
}
