{
  description = "tcarrio's NixOS and Home Manager Configuration";

  nixConfig = {
    extra-substituters = [
      "https://cache.nixos.org"
      "https://cache.flakehub.com"
      "https://nix-community.cachix.org"
      "https://nix-darwin.cachix.org"
    ];
    extra-trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      "cache.flakehub.com-3:hJuILl5sVK4iKm86JzgdXW12Y2Hwd5G07qKtHTOcDCM="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "nix-darwin.cachix.org-1:G6r3FhSkSwRCZz2d8VdAibhqhqxQYBQsY3mW6qLo5pA="
    ];
    extra-trusted-substituters = [
      "https://cache.nixos.org"
    ];
  };

  outputs =
    {
      self,
      nix-formatter-pack,
      nixpkgs,
      devshells,
      nix-darwin,
      bun2nix,
      nixvim,
      uv2nix,
      pyproject-nix,
      pyproject-build-systems,
      ...
    }@inputs:
    let
      # https://nixos.wiki/wiki/FAQ/When_do_I_update_stateVersion
      stateVersion = "24.05";

      inherit (self) outputs;
      inherit (nixpkgs) lib;
      libx = import ./lib {
        inherit
          self
          inputs
          outputs
          stateVersion
          ;
      };
      overlays = libx.mkOverlays { };

      mkPkgsForSystemFromInput =
        system: input:
        import input {
          inherit system;
          config = {
            allowUnfree = true;
          };
          overlays = builtins.attrValues overlays;
        };

      mkSystemFlakeShell =
        system:
        let
          mkPkgsFromInput = mkPkgsForSystemFromInput system;
          pkgs = mkPkgsFromInput nixpkgs;
          darwinNixPkgs = if pkgs.stdenv.isDarwin then nix-darwin.packages.${system} else { };
          bun2NixPkg = bun2nix.packages.${system}.default;
        in
        shellOptionsFactory:
        pkgs.mkShell (
          (shellOptionsFactory { inherit pkgs darwinNixPkgs bun2NixPkg; })
          // {
            NIX_CONFIG = "experimental-features = nix-command flakes pipe-operators";
          }
        );

      devShellFactory =
        { pkgs, bun2NixPkg, ... }:
        {
          packages =
            (with pkgs; [
              home-manager
              git
              cargo
              gcc
              go-task
              wakeonlan
              jq
              nix-converter
            ])
            ++ (with pkgs.unstable; [
              bun
              bun2NixPkg
              flyctl
            ]);
        };
    in
    {
      # Library surface: every module individually addressable for external
      # consumers (nixcfg.homeManagerModules.git, ...), with `default` as the
      # full aggregate for backwards compatibility with internal hosts.
      nixosModules = {
        default = import ./modules/nixos/default.nix;
        console = import ./modules/nixos/console/default.nix;
        desktop = import ./modules/nixos/desktop/default.nix;
        hardware = import ./modules/nixos/hardware/default.nix;
        services = import ./modules/nixos/services/default.nix;
        virt = import ./modules/nixos/virt/default.nix;

        # Fully-composed base for host trees consuming nixcfg as a module
        # library: the aggregate module tree plus the flake-input modules
        # every host historically got from mkHost (disko, vscode-server,
        # NixVirt, handy). Consumers provide their own agenix module and
        # host tree, then set oxc.host.* metadata. Host metadata arrives
        # via options, not specialArgs.
        host-base = {
          imports = [
            ./modules/nixos/host-base
            ./modules/nixos
            inputs.disko.nixosModules.disko
            inputs.vscode-server.nixosModules.default
            inputs.NixVirt.nixosModules.default
            {
              _module.args.nixvirtLib = inputs.NixVirt.lib;
            }
            inputs.handy.nixosModules.default
            (
              { config, lib, ... }:
              {
                # Registry of nixcfg's locked inputs so nix3/nix-path commands
                # on the host stay consistent with the core's pins. Consumers
                # with their own additional inputs merge theirs on top.
                nix.registry = lib.mapAttrs (_: value: { flake = value; }) inputs;
                nix.nixPath = lib.mapAttrsToList (key: value: "${key}=${value.to.path}") config.nix.registry;
              }
            )
          ];
        };

        # Orca's nixos-hardware profile, composed so the host tree needs
        # no nixos-hardware input of its own.
        hardware-intel-pc = {
          imports = with inputs.nixos-hardware.nixosModules; [
            common-cpu-intel
            common-pc
            common-pc-ssd
          ];
        };

        # NUC-fleet profile (see eru hosts/profiles/nuc.nix): adds the
        # integrated Intel GPU on top of the plain Intel PC set.
        hardware-intel-nuc = {
          imports = with inputs.nixos-hardware.nixosModules; [
            common-cpu-intel
            common-gpu-intel
            common-pc
            common-pc-ssd
          ];
        };

        # Individual mixins external host trees compose into their builds
        # (host trees cannot reach nixcfg's mixin directory by path).
        grub-legacy-boot = import ./nixos/mixins/hardware/grub-legacy-boot.nix;
        media-group = import ./nixos/mixins/permissions/groups/media.nix;
        users-archon = import ./nixos/mixins/users/archon;
      };
      homeManagerModules = {
        default = import ./modules/home-manager/default.nix;
        ai = import ./modules/home-manager/ai/default.nix;
        gh-dash = import ./modules/home-manager/gh-dash/default.nix;
        console = import ./modules/home-manager/console/default.nix;
        desktop = import ./modules/home-manager/desktop/default.nix;
        amethyst = import ./modules/home-manager/amethyst.nix;
        atuin = import ./modules/home-manager/console/atuin.nix;
        aws = import ./modules/home-manager/aws.nix;
        copy-files = import ./modules/home-manager/copy-files.nix;
        apt = import ./modules/home-manager/apt.nix;
        endcord = import ./modules/home-manager/endcord.nix;
        github = import ./modules/home-manager/github.nix;
        harlequin = import ./modules/home-manager/harlequin.nix;
        palette = import ./modules/home-manager/palette.nix;
        profiles = import ./modules/home-manager/profiles/default.nix;
        session = import ./modules/home-manager/session.nix;
        serena = import ./modules/home-manager/serena.nix;
        sqlit = import ./modules/home-manager/sqlit.nix;
        zed = import ./modules/home-manager/zed.nix;
      };
      darwinModules = {
        default = import ./modules/darwin/default.nix;
        desktop = import ./modules/darwin/desktop/default.nix;
        services = import ./modules/darwin/services/default.nix;
      };

      # Library helpers (mkHome/mkHost/mkDarwin/mkOverlays/forAll*) for
      # external consumers; internally these are used via libx.
      lib = libx;
    }
    // {
      checks = libx.forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          web-wrappers = import ./tests/web-wrappers.nix { inherit inputs pkgs system; };
        }
      );

      apps = libx.forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};

          mkShellApp =
            {
              name ? "script.sh",
              runtimeInputs ? [ ],
              ...
            }@opts:
            pkgs.writeShellApplication (opts // { inherit name runtimeInputs; });

          mkShellAppPath =
            opts:
            let
              app = mkShellApp opts;
            in
            "${app}/bin/${app.name}";
        in
        {
          build-rolling = {
            type = "app";
            program = mkShellAppPath {
              text = builtins.readFile ./scripts/shell/build-rolling.sh;
            };
          };
        }
      );

      # home-manager switch -b backup --flake $HOME/0xc/nixcfg
      # nix build .#homeConfigurations."tcarrio@ripper".activationPackage
      homeConfigurations = {
        # .iso images
        "nixos@iso-nuc" = libx.mkHome {
          hostname = "iso-nuc";
          username = "nixos";
        };

        # Workstations
        "tcarrio@gokin" = libx.mkHome {
          hostname = "gokin";
          username = "tcarrio";
          platform = "aarch64-darwin";
          desktop = "aqua";
        };
        "thomascarrio@greybox" = libx.mkHome {
          hostname = "greybox";
          username = "thomascarrio";
          platform = "x86_64-linux";
          desktop = "gnome";
        };
        "tcarrio@astral" = libx.mkHome {
          hostname = "astral";
          username = "tcarrio";
          platform = "aarch64-darwin";
          desktop = "aqua";
        };
        "tcarrio@obsidian" = libx.mkHome {
          hostname = "obsidian";
          username = "tcarrio";
          desktop = "gnome";
        };
        "tcarrio@void" = libx.mkHome {
          hostname = "void";
          username = "tcarrio";
          desktop = "cosmic";
        };
        "tcarrio@t510" = libx.mkHome {
          hostname = "t510";
          username = "tcarrio";
          desktop = "pantheon";
        };
        "tcarrio@vm" = libx.mkHome {
          hostname = "vm";
          username = "tcarrio";
          desktop = "gnome";
        };
        "tcarrio@chasm" = libx.mkHome {
          hostname = "chasm";
          username = "tcarrio";
          desktop = "i3";
        };
      };

      # Support for nix-darwin workstations
      # - darwin-rebuild build --flake .#gokin
      darwinConfigurations = {
        "astral" = libx.mkDarwin {
          username = "tcarrio";
          hostname = "astral";
          stateVersion = 4;
          determinate = false;
          desktop = "aqua";
        };
        "gokin" = libx.mkDarwin {
          username = "tcarrio";
          hostname = "gokin";
          stateVersion = 4;
          determinate = true;
          desktop = "aqua";
        };
      };

      nixosConfigurations = {
        # .iso images
        #  - nix build .#nixosConfigurations.{iso-console|iso-desktop}.config.system.build.isoImage
        iso-nuc = libx.mkHost {
          systemType = "iso";
          hostname = "iso-nuc";
          username = "nixos";
          installer = nixpkgs + "/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix";
          determinate = false;
        };
        iso-console = libx.mkHost {
          systemType = "iso";
          hostname = "iso-console";
          username = "nixos";
          installer = nixpkgs + "/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix";
          determinate = false;
        };
        iso-desktop = libx.mkHost {
          systemType = "iso";
          hostname = "iso-desktop";
          username = "nixos";
          installer = nixpkgs + "/nixos/modules/installer/cd-dvd/installation-cd-graphical-calamares.nix";
          desktop = "gnome";
          determinate = false;
        };
        iso-recovery-console = libx.mkHost {
          systemType = "iso";
          hostname = "iso-recovery";
          username = "nixos";
          installer = nixpkgs + "/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix";
          determinate = false;
        };
        iso-recovery-desktop = libx.mkHost {
          systemType = "iso";
          hostname = "iso-recovery";
          username = "nixos";
          installer = nixpkgs + "/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix";
          desktop = "cinnamon";
          determinate = false;
        };
        netboot-console = libx.mkHost {
          systemType = "iso";
          hostname = "netboot-iso-console";
          username = "nixos";
          installer = nixpkgs + "/nixos/modules/installer/netboot/netboot-minimal.nix";
          determinate = false;
        };

        # Workstations
        #  - sudo nixos-rebuild switch --flake $HOME/0xc/nixcfg
        #  - nix build .#nixosConfigurations.ripper.config.system.build.toplevel
        obsidian = libx.mkHost {
          systemType = "workstation";
          hostname = "obsidian";
          username = "tcarrio";
          desktop = "gnome";
        };
        void = libx.mkHost {
          systemType = "workstation";
          hostname = "void";
          username = "tcarrio";
          desktop = "cosmic";
        };
        t510 = libx.mkHost {
          systemType = "workstation";
          hostname = "t510";
          username = "tcarrio";
          desktop = "pantheon";
          includeDisks = false;
        };
        t510-headless = libx.mkHost {
          systemType = "workstation";
          hostname = "t510-headless";
          username = "tcarrio";
        };
        chasm = libx.mkHost {
          systemType = "workstation";
          hostname = "chasm";
          username = "tcarrio";
          desktop = "i3";
        };

        # Servers
        # Can be executed locally:
        #  - sudo nixos-rebuild switch --flake $HOME/0xc/nixcfg
        #
        # Or remotely:
        #  - nixos-rebuild switch --fast --flake .#${HOST} \
        #      --target-host ${USERNAME}@${HOST}.${TAILNET} \
        #      --build-host  ${USERNAME}@${HOST}.${TAILNET}
        nuc0 = libx.mkHost {
          systemType = "server";
          hostname = "nuc0";
          username = "archon";
        };
        nuc1 = libx.mkHost {
          systemType = "server";
          hostname = "nuc1";
          username = "archon";
        };
        nuc2 = libx.mkHost {
          systemType = "server";
          hostname = "nuc2";
          username = "archon";
        };
        nuc3 = libx.mkHost {
          systemType = "server";
          hostname = "nuc3";
          username = "archon";
        };
        nuc4 = libx.mkHost {
          systemType = "server";
          hostname = "nuc4";
          username = "archon";
        };
        nuc5 = libx.mkHost {
          systemType = "server";
          hostname = "nuc5";
          username = "archon";
        };
        nuc6 = libx.mkHost {
          systemType = "server";
          hostname = "nuc6";
          username = "archon";
        };
        nuc7 = libx.mkHost {
          systemType = "server";
          hostname = "nuc7";
          username = "archon";
        };
        nuc8 = libx.mkHost {
          systemType = "server";
          hostname = "nuc8";
          username = "archon";
        };
        nuc9 = libx.mkHost {
          systemType = "server";
          hostname = "nuc9";
          username = "archon";
        };

        # Consumer-shaped orca: plain nixosSystem over the exposed module
        # surface (nixosModules.host-base + hardware-intel-pc), no mkHost,
        # no specialArgs. Identical composition to what an external flake
        # (eru) uses to build this host — the pattern hosts/orca proves.
        orca = nixpkgs.lib.nixosSystem {
          modules = [
            outputs.nixosModules.host-base
            outputs.nixosModules.hardware-intel-pc
            inputs.agenix.nixosModules.default
            {
              nixpkgs.overlays = [ inputs.agenix.overlays.default ];
            }
            {
              nixpkgs.overlays = builtins.attrValues outputs.overlays;
            }
            ./hosts/orca
          ];
        };

        phoenix = libx.mkHost {
          systemType = "server";
          hostname = "phoenix";
          username = "archon";
        };

        "nix-proxy-droplet" = libx.mkHost {
          systemType = "server";
          hostname = "nix-proxy-droplet";
          username = "archon";
          includeDisks = false;
        };
      };

      # Devshell for bootstrapping; acessible via 'nix develop' or 'nix-shell' (legacy)
      devShells =
        (libx.forAllDarwin (
          system:
          let
            mkFlakeShell = mkSystemFlakeShell system;
          in
          devshells.devShells.${system}
          // rec {
            default = mkFlakeShell (
              {
                pkgs,
                darwinNixPkgs,
                bun2NixPkg,
                ...
              }:
              {
                packages = with pkgs; [
                  home-manager
                  darwinNixPkgs.darwin-rebuild
                  git
                  unstable.bun
                  nixd
                  go-task
                  nix-converter
                  jq
                  bun2NixPkg
                  self.packages.${system}.gh-composer-auth
                  # TODO: Fix gqurl package
                  # self.packages.${system}.gqurl
                  # TODO: Re-enable support for mac-launcher with system-contextual pkgs
                  # self.packages.${system}.mac-launcher
                  self.packages.${system}.nixvim
                ];
              }
            );
            dev = default;
          }
        ))
        // (libx.forAllLinux (
          system:
          let
            mkFlakeShell = mkSystemFlakeShell system;
          in
          rec {
            installers = mkFlakeShell (
              { pkgs, ... }:
              {
                packages = with pkgs; [
                  nix
                  home-manager
                  git
                  nix-converter
                  jq
                  self.packages.${system}.gh-composer-auth
                  # TODO: Fix gqurl package
                  # self.packages.${system}.gqurl
                  self.packages.${system}.nixvim
                ];
              }
            );
            default = dev;
            dev = mkFlakeShell devShellFactory;
          }
          // devshells.devShells.${system}
        ));

      # nix fmt
      formatter = libx.forAllSystems (
        system:
        nix-formatter-pack.lib.mkFormatter {
          pkgs = nixpkgs.legacyPackages.${system};
          config.tools = {
            alejandra.enable = false;
            deadnix.enable = true;
            nixfmt.enable = true;
            statix.enable = true;
          };
        }
      );

      # Custom packages and modifications, exported as overlays
      inherit overlays;

      # Custom packages; acessible via 'nix build', 'nix shell', etc
      packages =
        let
          mkNuc =
            user: name:
            libx.mkGeneratorImage {
              systemType = "server";
              hostname = name;
              username = user;
            };
        in
        libx.forAllSystems (
          system:
          let
            pkgs = mkPkgsForSystemFromInput system nixpkgs;
            mkStandardBun = libx.mkBunDerivation inputs.bun2nix.packages.${system}.default;
            uv2nixLib = {
              inherit uv2nix pyproject-nix pyproject-build-systems;
              python = pkgs.python311;
            };
            localPackages = import ./pkgs {
              inherit
                pkgs
                mkStandardBun
                nixvim
                uv2nixLib
                ;
              nixcfgSource = self;
            };
          in
          (lib.optionalAttrs (system == "x86_64-linux") {
            # TODO: Linode image is still too large: reduction with `qemu-img resize --shrink ./nixos.img 5.5G` didn't error out but image will not boot
            # linode-base-image = libx.mkGeneratorImage { systemType = "server"; hostname = "linode-base-image"; username = "archon"; format = "linode"; diskSize = 5120; };
            digital-ocean-base-image = libx.mkGeneratorImage {
              systemType = "server";
              hostname = "generic-base-image";
              username = "archon";
              format = "do";
            };

            ## NUC server configurations
            system-image-nuc0 = mkNuc "archon" "nuc0";
            system-image-nuc1 = mkNuc "archon" "nuc1";
            system-image-nuc2 = mkNuc "archon" "nuc2";
            system-image-nuc3 = mkNuc "archon" "nuc3";
            system-image-nuc4 = mkNuc "archon" "nuc4";
            system-image-nuc5 = mkNuc "archon" "nuc5";
            system-image-nuc6 = mkNuc "archon" "nuc6";
            system-image-nuc7 = mkNuc "archon" "nuc7";
            system-image-nuc8 = mkNuc "archon" "nuc8";
            system-image-nuc9 = mkNuc "archon" "nuc9";

            # Installer utility
            install-system = pkgs.writeShellApplication {
              name = "install-system";
              text = builtins.readFile ./scripts/shell/install.sh;
              runtimeInputs = [
                inputs.disko.packages.${system}.disko
              ]
              ++ (with pkgs; [
                nixos-install
                git
                gum
              ]);
            };
          })
          // localPackages
        );
    };

  inputs = {
    # Primary source from FlakeHub follows the current release cycle, e.g. 26.05.
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";

    # You can access packages and modules from different nixpkgs revs at the
    # same time. See 'unstable-packages' overlay in 'overlays/default.nix'.
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs-trunk.url = "github:nixos/nixpkgs/master";
    # TEMPORARY: security-patch requirement (nodejs_24 24.22.1 is on staging, not
    # yet on master). Remove once it reaches master via staging-next.
    nixpkgs-staging.url = "github:nixos/nixpkgs/staging";

    agenix.url = "github:ryantm/agenix";
    agenix.inputs.nixpkgs.follows = "nixpkgs";

    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";

    home-manager.url = "github:nix-community/home-manager/release-26.05";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    # Chaotic's Nyx provides many additional packages like NordVPN
    chaotic.url = "github:chaotic-cx/nyx/nyxpkgs-unstable";
    chaotic.inputs.nixpkgs.follows = "nixpkgs-unstable";

    nix-formatter-pack.url = "github:Gerschtli/nix-formatter-pack";
    nix-formatter-pack.inputs.nixpkgs.follows = "nixpkgs";

    nixos-hardware.url = "github:NixOS/nixos-hardware/master";

    vscode-server.url = "github:msteen/nixos-vscode-server";
    vscode-server.inputs.nixpkgs.follows = "nixpkgs";

    devshells.url = "github:tcarrio/devshells";
    devshells.inputs.nixpkgs.follows = "nixpkgs-unstable";

    # Darwin support with nix-darwin
    nix-darwin.url = "github:LnL7/nix-darwin/nix-darwin-26.05";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs";

    # nixos-generators for sdcard and raw disk install generation
    nixos-generators.url = "github:tcarrio/nixos-generators";
    nixos-generators.inputs.nixpkgs.follows = "nixpkgs";

    # Extended Flatpak configuration
    flatpaks.url = "github:in-a-dil-emma/declarative-flatpak/latest";

    # Bun packaging
    bun2nix.url = "github:baileyluTCD/bun2nix";
    bun2nix.inputs.nixpkgs.follows = "nixpkgs";

    # Python uv packaging (uv2nix)
    pyproject-nix.url = "github:pyproject-nix/pyproject.nix";
    pyproject-nix.inputs.nixpkgs.follows = "nixpkgs";

    uv2nix.url = "github:pyproject-nix/uv2nix";
    uv2nix.inputs.pyproject-nix.follows = "pyproject-nix";
    uv2nix.inputs.nixpkgs.follows = "nixpkgs";

    pyproject-build-systems.url = "github:pyproject-nix/build-system-pkgs";
    pyproject-build-systems.inputs.pyproject-nix.follows = "pyproject-nix";
    pyproject-build-systems.inputs.uv2nix.follows = "uv2nix";
    pyproject-build-systems.inputs.nixpkgs.follows = "nixpkgs";

    # Nixvim for neovim configuration
    nixvim.url = "github:nix-community/nixvim";
    nixvim.inputs.nixpkgs.follows = "nixpkgs-unstable";

    # Determinate Nix modules
    determinate.url = "https://flakehub.com/f/DeterminateSystems/determinate/*";

    # Hyprvibe (Hyprland) setup
    hyprvibe.url = "github:tcarrio/hyprvibe";

    # Ghostty theming
    ghostty-catppuccin.url = "github:catppuccin/ghostty";
    ghostty-catppuccin.flake = false;

    # cursor-voice-plugin
    cursor-voice-plugin.url = "github:tcarrio/cursor-voice-plugin";
    cursor-voice-plugin.inputs.nixpkgs.follows = "nixpkgs-unstable";

    # Declarative libvirt KVM management
    NixVirt.url = "https://flakehub.com/f/AshleyYakeley/NixVirt/*.tar.gz";
    NixVirt.inputs.nixpkgs.follows = "nixpkgs";

    # Handy: Speech-to-text assistant
    handy.url = "github:cjpais/Handy/v0.7.12";

    # Zen browser for NixOS
    zen-browser.url = "github:youwen5/zen-browser-flake";
    zen-browser.inputs.nixpkgs.follows = "nixpkgs";
  };
}
