{
  description = "motiejus/config";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    systems = {
      url = "github:nix-systems/default";
      flake = false;
    };
    flake-utils = {
      url = "github:numtide/flake-utils";
      inputs.systems.follows = "systems";
    };
    flake-compat.url = "github:nix-community/flake-compat";
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager.url = "github:nix-community/home-manager/release-26.05";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    deploy-rs = {
      url = "github:serokell/deploy-rs";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-compat.follows = "flake-compat";
        utils.follows = "flake-utils";
      };
    };

    zig = {
      url = "github:mitchellh/zig-overlay";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-compat.follows = "flake-compat";
        systems.follows = "systems";
      };
    };

    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/nix-darwin-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-index-database.url = "github:Mic92/nix-index-database";
    nix-index-database.inputs.nixpkgs.follows = "nixpkgs";

    lt-maps = {
      url = "git+https://git.jakstys.lt/lt-maps.git?shallow=0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    pre-commit-hooks = {
      url = "github:cachix/pre-commit-hooks.nix";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-compat.follows = "flake-compat";
      };
    };
  };

  nixConfig = {
    trusted-substituters = "https://cache.nixos.org/";
    trusted-public-keys = "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=";
    extra-experimental-features = "nix-command flakes";
  };

  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-unstable,
      agenix,
      deploy-rs,
      flake-utils,
      home-manager,
      nixos-hardware,
      nix-index-database,
      nur,
      zig,
      nix-darwin,
      ...
    }@inputs:
    let
      myData = import ./data.nix;

      # Systems we build for: the NixOS hosts are all x86_64-linux, macworx is
      # aarch64-darwin. Notably excludes x86_64-darwin, which some of our
      # inputs (e.g. pre-commit-hooks.nix) no longer support.
      mySystems = [
        "x86_64-linux"
        "aarch64-darwin"
      ];

      # deploy-rs.lib, but its activate-rs runs nixpkgs' deploy-rs (cached,
      # and the same build as the deploy CLI) instead of compiling the input.
      deployLib = nixpkgs.lib.genAttrs mySystems (
        system:
        (import nixpkgs {
          inherit system;
          overlays = [
            deploy-rs.overlays.default
            (_: prev: {
              deploy-rs = prev.deploy-rs // {
                inherit (nixpkgs.legacyPackages.${system}) deploy-rs;
              };
            })
          ];
        }).deploy-rs.lib
      );

      baseOverlays = [
        nur.overlays.default
        zig.overlays.default

        (
          final: super:
          rec {
            gamja = super.callPackage ./pkgs/gamja.nix { };
            lt-shelters = super.callPackage ./pkgs/lt-shelters.nix { };
            weather = super.callPackage ./pkgs/weather { };
            google-backup = super.callPackage ./pkgs/google-backup { };
            tmuxbash = super.callPackage ./pkgs/tmuxbash.nix { };
            lt-maps = inputs.lt-maps.packages.${final.stdenv.hostPlatform.system}.compressed;
            # The callPackage set (where `override` lives), forced only by mbFontsDir.
            lt-maps-set = inputs.lt-maps.legacyPackages.${final.stdenv.hostPlatform.system};
            # nixpkgs' zig carries the setup hook (--release=safe, -Dcpu=baseline,
            # hermetic cache) and fetchDeps; 26.05 stops at 0.16.
            rita-jakst-publisher = final.callPackage ./pkgs/rita-jakst-publisher.nix {
              zig = final.pkgs-unstable.zig_0_17;
            };
            compressDrvWebEtag = final.callPackage ./pkgs/compress-drv-web-etag.nix { };
            up-jakstys-lt = final.callPackage ./pkgs/up-jakstys-lt.nix { };
            unison = super.unison.override { enableX11 = false; }; # no gtk
          }
          // super.lib.optionalAttrs super.stdenv.hostPlatform.isDarwin {
            # fish gets SIGKILL in nix sandbox on darwin, breaking direnv tests
            direnv = super.direnv.overrideAttrs { doCheck = false; };
            xscreensaver-mac = super.callPackage ./pkgs/xscreensaver-mac.nix { };
            gnu-prefixed = super.callPackage ./pkgs/gnu-prefixed.nix { };
          }
          // super.lib.optionalAttrs super.stdenv.hostPlatform.isLinux rec {
            stagit-ng = super.callPackage ./pkgs/stagit-ng.nix { };
            nicer = super.callPackage ./pkgs/nicer.nix { };
            mem-limit-run = super.callPackage ./pkgs/mem-limit-run.nix { };
            inherit (super.callPackage ./pkgs/agent-sandboxes.nix { inherit mem-limit-run; })
              claudes
              codexs
              ;
            chronoctl = super.callPackage ./pkgs/chronoctl.nix { };
            # Drop once stable ffmpeg-headless links SVT-AV1 v4.0.1+ (or backports
            # merged MRs !2572 and !2600): the EOF fix and its slot-0 correction.
            # Stable version/status:
            # https://github.com/NixOS/nixpkgs/blob/nixos-26.05/pkgs/by-name/sv/svt-av1/package.nix
            inherit
              (super.callPackage ./pkgs/timelapse { ffmpeg-headless = final.pkgs-unstable.ffmpeg-headless; })
              timelapse-merger
              timelapse-videomaker
              timelapse-daily
              timelapse-reap
              ;
            timelapse-web = super.callPackage ./pkgs/timelapse-web {
              ffmpeg-headless = final.pkgs-unstable.ffmpeg-headless;
            };

            mkDebianLive = super.callPackage ./pkgs/mrescue-debian.nix { };
            mrescue-debian-xfce = mkDebianLive {
              flavor = "xfce";
              version = "13.3.0";
              hash = "sha256-xvHLR2gOOdsTIu7FrOZdxgfG6keqniEhhf9ywJmtNXQ=";
            };

            # NixOS netboot rescue image
            # Note: Update URL and hash manually from https://nixos.org/download
          }
          // {
            pkgs-unstable = import nixpkgs-unstable {
              inherit (super.stdenv.hostPlatform) system;
              config.allowUnfree = true;
            };
            # Go toolchain and Go dev tools, all built with one pinned `go`, for hosts
            # that set mj.profiles.devtools.goPackages to it. Kept separate from
            # pkgs-unstable: overriding `go` there changes libcap (Go bindings) and
            # thus rebuilds most of unstable from source.
            pkgs-go = import nixpkgs-unstable {
              inherit (super.stdenv.hostPlatform) system;
              overlays = [
                (_self: super: {
                  go = super.go_1_27;
                  buildGoModule = super.buildGo127Module;
                  # Go 1.27.2 writes export data v5, which needs golang.org/x/tools
                  # >= v0.50.0. Drop these once nixpkgs has these versions.
                  go-tools = super.go-tools.overrideAttrs (
                    finalAttrs: _: {
                      version = "2026.2.2";
                      src = super.fetchFromGitHub {
                        owner = "dominikh";
                        repo = "go-tools";
                        tag = finalAttrs.version;
                        hash = "sha256-nmcXIQf9Mws4CMQDKQ1NUYHLYkm+ggSnh5sDiuvdnK4=";
                      };
                      vendorHash = "sha256-YC+DQZ3xjLGzhUXq/KBYhi1PGE63hBFaFor+XUZE1Ng=";
                    }
                  );
                  errcheck = super.errcheck.overrideAttrs (
                    finalAttrs: _: {
                      version = "1.30.0";
                      src = super.fetchFromGitHub {
                        owner = "kisielk";
                        repo = "errcheck";
                        rev = "v${finalAttrs.version}";
                        hash = "sha256-3oap11vNjA7YZAFEkVTkZgXuJW5PRPvGkSYoAVo//8M=";
                      };
                      vendorHash = "sha256-sFcuL18a8Jw/e3qphOzrm/ORu8zJWY5B9refZCrCWeY=";
                    }
                  );
                })
              ];
            };
          }
        )
      ];

    in
    {
      #inherit (nixpkgs) legacyPackages;

      nixosConfigurations = {
        toolshed = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          modules = [
            { nixpkgs.overlays = baseOverlays; }
            ./hosts/toolshed/configuration.nix
            home-manager.nixosModules.home-manager

            agenix.nixosModules.default
          ];
          specialArgs = {
            inherit myData;
          }
          // inputs;
        };

        minimal = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          modules = [
            { nixpkgs.overlays = baseOverlays; }
            ./hosts/minimal/configuration.nix
            home-manager.nixosModules.home-manager

            agenix.nixosModules.default
          ];
          specialArgs = {
            inherit myData;
          }
          // inputs;
        };

        fwminex = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          modules = [
            { nixpkgs.overlays = baseOverlays; }
            ./hosts/fwminex/configuration.nix
            home-manager.nixosModules.home-manager
            nixos-hardware.nixosModules.framework-12th-gen-intel

            agenix.nixosModules.default
          ];

          specialArgs = {
            inherit myData;
          }
          // inputs;
        };

        vno3-nk = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          modules = [
            { nixpkgs.overlays = baseOverlays; }
            ./hosts/vno3-nk/configuration.nix
            home-manager.nixosModules.home-manager
            agenix.nixosModules.default
          ];

          specialArgs = {
            inherit myData;
          }
          // inputs;
        };

        vno1-gdrx = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          modules = [
            { nixpkgs.overlays = baseOverlays; }
            ./hosts/vno1-gdrx/configuration.nix
            home-manager.nixosModules.home-manager
            nix-index-database.nixosModules.nix-index

            agenix.nixosModules.default
          ];

          specialArgs = {
            inherit myData;
          }
          // inputs;
        };

        fra1-c = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          modules = [
            { nixpkgs.overlays = baseOverlays; }
            agenix.nixosModules.default
            home-manager.nixosModules.home-manager
            ./hosts/fra1-c/configuration.nix
          ];

          specialArgs = {
            inherit myData;
          }
          // inputs;
        };

        vno2-desk2 = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          modules = [
            { nixpkgs.overlays = baseOverlays; }
            ./hosts/vno2-desk2/configuration.nix
            home-manager.nixosModules.home-manager
            agenix.nixosModules.default
          ];

          specialArgs = {
            inherit myData;
          }
          // inputs;
        };

      };

      darwinConfigurations = {
        macworx = nix-darwin.lib.darwinSystem {
          modules = [
            { nixpkgs.overlays = baseOverlays; }
            ./hosts/macworx/configuration.nix
            home-manager.darwinModules.home-manager
            agenix.darwinModules.default
          ];
          specialArgs = {
            inherit myData;
          }
          // inputs;
        };
      };

      deploy.nodes = {
        fwminex = {
          hostname = "fwminex.jakst.vpn";
          profiles = {
            system = {
              sshUser = "motiejus";
              path = deployLib.x86_64-linux.activate.nixos self.nixosConfigurations.fwminex;
              user = "root";
            };
          };
        };

        vno1-gdrx = {
          hostname = "vno1-gdrx.jakst.vpn";
          profiles = {
            system = {
              sshUser = "motiejus";
              path = deployLib.x86_64-linux.activate.nixos self.nixosConfigurations.vno1-gdrx;
              user = "root";
            };
          };
        };

        vno3-nk = {
          hostname = "vno3-nk.jakst.vpn";
          profiles = {
            system = {
              sshUser = "motiejus";
              path = deployLib.x86_64-linux.activate.nixos self.nixosConfigurations.vno3-nk;
              user = "root";
            };
          };
        };

        fra1-c = {
          hostname = "fra1-c.jakst.vpn";
          profiles = {
            system = {
              sshUser = "motiejus";
              path = deployLib.x86_64-linux.activate.nixos self.nixosConfigurations.fra1-c;
              user = "root";
            };
          };
        };

        vno2-desk2 = {
          hostname = "vno2-desk2.jakst.vpn";
          profiles = {
            system = {
              sshUser = "motiejus";
              path = deployLib.x86_64-linux.activate.nixos self.nixosConfigurations.vno2-desk2;
              user = "root";
            };
          };
        };

      };
      checks = builtins.mapAttrs (
        system: deployLib:
        let
          pkgs = import nixpkgs { inherit system; };
        in
        deployLib.deployChecks self.deploy
        // {
          pre-commit-check = inputs.pre-commit-hooks.lib.${system}.run {
            src = ./.;
            # pre-commit's nativeCheckInputs pull in dotnet-sdk, go, cargo etc.;
            # pytestCheckHook leaks in via `identify` propagatedBuildInputs
            package = pkgs.pre-commit.overridePythonAttrs {
              doCheck = false;
              doInstallCheck = false;
              dontUsePytestCheck = true;
              nativeCheckInputs = [ ];
              preCheck = "";
              pytestFlags = [ ];
              disabledTests = [ ];
            };
            hooks = {
              statix.enable = true;
              deadnix.enable = true;
              nixfmt.enable = true;
            };
          };
        }
      ) deployLib;
    }
    // flake-utils.lib.eachSystem mySystems (
      system:
      let
        pkgs = import nixpkgs {
          inherit system;
          config.allowUnfree = true;
          overlays = baseOverlays;
        };
      in
      {
        devShells.default = pkgs.mkShellNoCC {
          GIT_AUTHOR_EMAIL = "motiejus@jakstys.lt";
          packages = [
            pkgs.nix-output-monitor
            pkgs.rage
            pkgs.age-plugin-yubikey
            agenix.packages.${system}.agenix
          ]
          ++ [
            pkgs.deploy-rs
          ];
          shellHook = (self.checks.${system}.pre-commit-check or { }).shellHook or "";
        };

        formatter = pkgs.nixfmt;
      }
    )

    // {
      packages = nixpkgs.lib.genAttrs mySystems (
        system:
        let
          pkgs = import nixpkgs {
            inherit system;
            overlays = baseOverlays;
          };
        in
        {
          inherit (pkgs) lt-maps up-jakstys-lt;
        }
        // nixpkgs.lib.optionalAttrs (system == "x86_64-linux") {
          inherit (pkgs)
            lt-shelters
            weather
            google-backup
            gamja
            chronoctl
            timelapse-web
            mrescue-debian-xfce
            ;

          # `nix build .#toolshed`: the toolshed ISO, in result/iso/.
          toolshed = self.nixosConfigurations.toolshed.config.system.build.isoImage;

          # `nix run .#chain-test`: hosts/toolshed/chain-test on its ISO.
          chain-test =
            let
              toolshed = self.nixosConfigurations.toolshed.config;
            in
            pkgs.writeShellApplication {
              name = "chain-test";
              runtimeInputs = with pkgs; [
                qemu
                vde2
                tmux
                socat
                openssh
              ];
              text = ''
                exec ${pkgs.bash}/bin/bash ${./hosts/toolshed/chain-test} \
                  ${toolshed.system.build.isoImage}/${toolshed.image.filePath} \
                  ${pkgs.OVMF.fd}/FV/OVMF.fd
              '';
            };
        }
      );
    };

}
