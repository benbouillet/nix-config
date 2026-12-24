{
  description = "Home Configurations";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    nix-private.url = "git+ssh://git@github.com/benbouillet/nix-private.git";

    hardware.url = "github:nixos/nixos-hardware?ref=master";

    nixos-raspberrypi.url = "github:nvmd/nixos-raspberrypi/main";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hex = {
      url = "github:anomalyco/hex";
      inputs.home-manager.follows = "home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixvim = {
      url = "github:nix-community/nixvim/nixos-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    stylix = {
      url = "github:danth/stylix/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixos-generators = {
      url = "github:nix-community/nixos-generators";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    NixVirt = {
      url = "github:AshleyYakeley/NixVirt/v0.6.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    impermanence = {
      url = "github:nix-community/impermanence";
    };

    mattpocock-skills = {
      url = "github:mattpocock/skills";
      flake = false;
    };
  };

  outputs =
    {
      nixpkgs,
      home-manager,
      nixos-generators,
      nixos-raspberrypi,
      ...
    }@inputs:
    let
      supportedSystems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
      pkgsFor =
        system:
        import nixpkgs {
          inherit system;
          config.allowUnfree = true;
        };

      username = "ben";

      # obiwan-only packages (x86_64)
      pkgs = pkgsFor "x86_64-linux";
      runs-on-cli = import ./packages/runs-on-cli/package.nix { inherit pkgs; };
      betaflight-configurator = import ./packages/betaflight-configurator.nix { inherit pkgs; };

      mkHost =
        {
          host,
          system ? "x86_64-linux",
          extraModules ? [ ],
          extraSpecialArgs ? { },
        }:
        nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = {
            inherit inputs host username;
          }
          // extraSpecialArgs;
          modules = [ ./hosts/${host}/configuration.nix ] ++ extraModules;
        };
    in
    {
      nixosConfigurations = {
        "obiwan" = mkHost {
          host = "obiwan";
          extraSpecialArgs = {
            inherit runs-on-cli betaflight-configurator;
          };
          extraModules = [
            home-manager.nixosModules.home-manager
            {
              home-manager = {
                extraSpecialArgs = {
                  inherit
                    username
                    inputs
                    runs-on-cli
                    betaflight-configurator
                    ;
                  host = "obiwan";
                };
                useGlobalPkgs = true;
                useUserPackages = true;
                backupFileExtension = "backup";
                sharedModules = [
                  inputs.sops-nix.homeManagerModules.default
                  inputs.hex.homeManagerModules.hex
                ];
                users.${username} = import ./hosts/obiwan/home.nix;
              };
            }
          ];
        };
        "chewie" = mkHost {
          host = "chewie";
          extraModules = [
            inputs.disko.nixosModules.disko
            inputs.sops-nix.nixosModules.sops
            inputs.impermanence.nixosModules.impermanence
          ];
        };
        "yoda" = mkHost {
          host = "yoda";
          extraModules = [
            inputs.disko.nixosModules.disko
            inputs.sops-nix.nixosModules.sops
            inputs.impermanence.nixosModules.impermanence
          ];
        };
        "leia" = mkHost {
          host = "leia";
          extraModules = [
            inputs.disko.nixosModules.disko
            inputs.sops-nix.nixosModules.sops
            inputs.impermanence.nixosModules.impermanence
          ];
        };
        "kylo" = nixos-raspberrypi.lib.nixosSystem {
          system = "aarch64-linux";
          specialArgs = {
            inherit inputs username;
            host = "kylo";
          };
          modules = [
            nixos-raspberrypi.nixosModules.raspberry-pi-4.base
            ./hosts/kylo/configuration.nix
            inputs.sops-nix.nixosModules.sops
            inputs.impermanence.nixosModules.impermanence
          ];
        };
      };
      packages = forAllSystems (system: {
        usbboot = nixos-generators.nixosGenerate {
          inherit system;
          format = "install-iso";
          modules = [
            {
              nix = {
                settings.experimental-features = [
                  "nix-command"
                  "flakes"
                ];
              };
              programs.git.enable = true;

              services.openssh = {
                enable = true;
                settings = {
                  PasswordAuthentication = false;
                  KbdInteractiveAuthentication = false;
                  PermitRootLogin = "prohibit-password";
                };
              };
              users.users.root.openssh.authorizedKeys.keys = [
                "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGgueapj7BN77sbhZ61B5VxL0sqrhr+H81OUDJibpeR2"
              ];
              networking.networkmanager.enable = true;
            }
          ];
        };
        rpi-installer = nixos-generators.nixosGenerate {
          format = "sd-aarch64-installer";
          system = "aarch64-linux";
          modules = [
            {
              sdImage = {
                firmwareSize = 512;
                firmwarePartitionID = "0x2178694e";
                rootPartitionUUID = "44444444-4444-4444-8888-888888888888";
              };

              nix = {
                settings.experimental-features = [
                  "nix-command"
                  "flakes"
                ];
              };
              programs.git.enable = true;

              services.openssh = {
                enable = true;
                settings = {
                  PasswordAuthentication = false;
                  KbdInteractiveAuthentication = false;
                  PermitRootLogin = "prohibit-password";
                };
              };
              users.users.root.openssh.authorizedKeys.keys = [
                "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGgueapj7BN77sbhZ61B5VxL0sqrhr+H81OUDJibpeR2"
              ];
              networking.networkmanager.enable = true;
            }
          ];
        };
      });

      devShells = forAllSystems (
        system:
        let
          spkgs = pkgsFor system;
          nixdeploy = spkgs.writeShellApplication {
            name = "nixdeploy";
            text = ''
              nixos-rebuild switch --flake ".#$1" \
                --target-host "$1" \
                --build-host "$1" \
                --sudo \
                --use-substitutes
            '';
          };
          scram-sha-256-build = spkgs.buildGoModule {
            name = "scram-sha-256";
            src = spkgs.fetchFromGitHub {
              owner = "supercaracal";
              repo = "scram-sha-256";
              rev = "v1.1.2";
              hash = "sha256-gl0q3q/24CALYuK9v23c9PZZPdmdSzkR6fAfLeLrgBA=";
            };
            vendorHash = "sha256-L7nK+w4CB2H3b6vL0ZoFfaRMgCmpqzQo8ThMM60C76I=";
          };
          scram-sha-256 = spkgs.writeShellApplication {
            name = "scram-sha-256";
            text = ''
              ${scram-sha-256-build}/bin/term
            '';
          };
          authelia-hash = spkgs.writeShellApplication {
            name = "authelia-hash";
            runtimeInputs = [ spkgs.authelia ];
            text = ''
              authelia crypto hash generate argon2 "$@"
            '';
          };
        in
        {
          default = spkgs.mkShell {
            name = "flake-dev";
            packages = with spkgs; [
              nixfmt
              nil
              deadnix
              statix
              renovate
              nixdeploy
              scram-sha-256
              authelia-hash
            ];
            shellHook = ''
              echo "Dev shell ready. Useful commands:"
              echo "  nix fmt"
              echo "  nil"
            '';
          };
        }
      );

      formatter = forAllSystems (system: (pkgsFor system).nixfmt);
    };
}
