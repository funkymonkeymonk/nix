{
  inputs,
  generatedDirectory ? ./generated,
}: let
  mkCatalogMachine = import ./mk-catalog-machine.nix;
  mkUser = import ../lib/mk-user.nix;
  nixosMachine = mkCatalogMachine {kind = "nixos";};
  darwinMachine = mkCatalogMachine {
    kind = "darwin";
    extraSpecialArgs = {inherit mkUser;};
  };
  sshKeyRegistry = import ../ssh-key-registry.nix;
  nixBuilderKeysFor = builderName:
    map (clientName: sshKeyRegistry.clients.${clientName}.publicKey)
    (builtins.filter (clientName: clientName != builderName) sshKeyRegistry.clientNames);
  opnixTokenInstallAt = tokenPath: {
    secrets.${tokenPath} = {
      secret = "OPNIX_SERVICE_ACCOUNT_TOKEN";
      owner = "0:0";
      mode = "0600";
    };
  };
  handMaintainedCatalog = {
    bootstrap = {
      kind = "nixos";
      secretProfile = "Personal";
      builder = "nixos";
      system = "x86_64-linux";
      hostname = null;
      modules = [
        ../../modules/common/core.nix
        ../../targets/bootstrap
        ../../modules/common/options.nix
      ];
      extraSpecialArgs = {};
      overrides = {};
    };

    type-nas = nixosMachine {
      secretProfile = "Opnix";
      disko = true;
      system = "x86_64-linux";
      hostname = "type-nas";
      install = opnixTokenInstallAt "/etc/opnix/token";
      nodeExporter.enable = true;
      modules = [
        ../archetypes/headless-server-nixos.nix
        ../../disk-configs/zfs-nas.nix
        ../../targets/hardware-facter.nix
        ../../machines/type-nas
      ];
      overrides = {
        autoUpgrade.flakeUrl = "github:funkymonkeymonk/nix#type-nas";
        tailscale.enable = false;
      };
    };

    type-server = nixosMachine {
      secretProfile = "Opnix";
      disko = true;
      system = "x86_64-linux";
      hostname = "type-server";
      install = opnixTokenInstallAt "/etc/opnix/token";
      nodeExporter.enable = true;
      modules = [
        ../archetypes/type-server.nix
        ../../disk-configs/single-disk-ext4.nix
        ../../targets/hardware-facter.nix
      ];
      overrides = {
        autoUpgrade.flakeUrl = "github:funkymonkeymonk/nix#type-server";
        tailscale.enable = false;
      };
    };

    type-server-arm = nixosMachine {
      secretProfile = "Opnix";
      disko = true;
      system = "aarch64-linux";
      hostname = "type-server-arm";
      install = opnixTokenInstallAt "/etc/opnix/token";
      nodeExporter.enable = true;
      modules = [
        ../archetypes/type-server.nix
        ../../disk-configs/single-disk-ext4.nix
        ../../targets/hardware-facter.nix
        ../../machines/type-server-arm
      ];
      overrides = {
        autoUpgrade.flakeUrl = "github:funkymonkeymonk/nix#type-server-arm";
        tailscale.enable = false;
      };
    };

    type-desktop = nixosMachine {
      secretProfile = "BuilderClients";
      disko = true;
      system = "x86_64-linux";
      hostname = "type-desktop";
      install = opnixTokenInstallAt "/etc/opnix-token";
      modules = [
        ../archetypes/desktop-nixos.nix
        ../../modules/nixos/desktop.nix
        ../../modules/nixos/ghostty-terminfo.nix
        ../../disk-configs/single-disk-ext4.nix
        ../../targets/hardware-facter.nix
        ../../machines/type-desktop
      ];
      overrides.autoUpgrade.flakeUrl = "github:funkymonkeymonk/nix#type-desktop";
    };

    installer-iso = {
      kind = "nixos";
      secretProfile = "Personal";
      builder = "nixos";
      system = "x86_64-linux";
      hostname = null;
      modules = [
        ../../targets/installer-iso/default.nix
      ];
      extraSpecialArgs = {inherit inputs;};
      overrides = {};
    };

    zero = nixosMachine {
      secretProfile = "Opnix";
      disko = true;
      system = "x86_64-linux";
      hostname = "zero";
      install = opnixTokenInstallAt "/etc/opnix-token";
      modules = [
        ../archetypes/desktop-nixos.nix
        ../../modules/nixos/desktop.nix
        ../../modules/nixos/gaming.nix
        ../../modules/nixos/streaming.nix
        ../../modules/services/caddy/nixos.nix
        ../../os/nixos.nix
        ../../disk-configs/zero.nix
        ../../modules/nixos/ghostty-terminfo.nix
        ../../machines/zero
      ];
      extraSpecialArgs = {mkUser = import ../lib/mk-user.nix;};
      overrides = {
        autoUpgrade.flakeUrl = "github:funkymonkeymonk/nix#zero";
        tailscale.enable = false;
      };
    };

    drlight = nixosMachine {
      secretProfile = "Opnix";
      disko = true;
      # Build the flake output through the Devenv Machines projection so the
      # auto-upgrade target matches exactly what `devenv machines apply` deploys
      # (facter hardware detection and Machines recovery/facts modules included).
      devenvManaged = true;
      system = "x86_64-linux";
      hostname = "drlight";
      install = opnixTokenInstallAt "/etc/opnix/token";
      nodeExporter.enable = true;
      modules = [
        ../archetypes/type-media-center.nix
        ../archetypes/type-observability.nix
        inputs.openchamber.nixosModules.openchamber
        ../../disk-configs/drlight.nix
        ../../modules/services/orca/nixos.nix
        ../../modules/nixos/media-storage.nix
        ../../modules/nixos/media-management.nix
        ../../modules/nixos/jellyfin-discord-notifications.nix
        ../../modules/nixos/media-indexers.nix
        ../../modules/nixos/onepacerr.nix
        ../../modules/nixos/ultra-media-download-stage.nix
        ../../modules/nixos/tailscale-home-dns.nix
        ../../modules/nixos/ghostty-terminfo.nix
        ../../machines/drlight
      ];
      extraSpecialArgs = {mkUser = import ../lib/mk-user.nix;};
      overrides = {
        autoUpgrade.flakeUrl = "github:funkymonkeymonk/nix#drlight";
        tailscale = {
          enable = true;
          authKeyTags = ["tag:home-lab" "tag:media-center"];
        };
      };
    };

    wweaver = darwinMachine {
      secretProfile = "BuilderClients";
      system = "aarch64-darwin";
      hostname = "wweaver";
      install = opnixTokenInstallAt "/etc/opnix-token";
      modules = [
        ../../modules/services/bifrost/darwin.nix
        ../../modules/services/omlx/darwin.nix
        ../../modules/home-manager/aerospace.nix
        ../../machines/wweaver
      ];
    };

    MegamanX = darwinMachine {
      secretProfile = "MegamanX";
      system = "aarch64-darwin";
      hostname = "MegamanX";
      install = opnixTokenInstallAt "/etc/opnix-token";
      nodeExporter.enable = true;
      modules = [
        ../archetypes/headless-inference-darwin.nix
        ({
          lib,
          pkgs,
          ...
        }: let
          nixBuilderKeys = nixBuilderKeysFor "MegamanX";
        in {
          system.stateVersion = 4;
          system.primaryUser = "monkey";

          # Rate-limit failures must not make launchd restart Opnix in a tight loop.
          launchd.daemons.opnix-secrets.serviceConfig.KeepAlive = lib.mkForce false;

          # This hidden account exposes only the Nix daemon protocol to registered builder clients.
          users.knownUsers = ["nixbuilder"];
          users.users.nixbuilder = {
            uid = 502;
            gid = 20;
            description = "Restricted Nix remote builder";
            home = "/var/empty";
            shell = pkgs.bashInteractive;
            ignoreShellProgramCheck = true;
            isHidden = true;
            createHome = false;
            openssh.authorizedKeys.keys = nixBuilderKeys;
          };

          services.openssh.extraConfig = lib.mkForce ''
            PermitRootLogin no
            PubkeyAuthentication yes
            PasswordAuthentication yes
            AllowAgentForwarding yes

            Match User nixbuilder
              AuthenticationMethods publickey
              PasswordAuthentication no
              KbdInteractiveAuthentication no
              AllowAgentForwarding no
              AllowTcpForwarding no
              PermitTTY no
              X11Forwarding no
              ForceCommand /nix/var/nix/profiles/default/bin/nix-daemon --stdio

            Match all
          '';

          environment.systemPackages = with pkgs;
            [
              clang
              python3
              nodejs
              yarn
              gh-dash
              slidev-cli
              mergiraf
            ]
            ++ lib.optional (pkgs ? yaks) pkgs.yaks;

          environment.shellAliases = {
            yl = "yx ls";
            yla = "yx ls --all";
            ya = "yx add";
            yd = "yx done";
            ys = "yx sync";
          };
        })
      ];
      overrides =
        mkUser "monkey" "me@willweaver.dev"
        // {
          onepassword = {
            defaultVault = "Opnix";
            sudoPasswordRef = "MegamanX Sudo Password/password";
            secrets = {
              bifrostAdminUsername = {
                reference = "Bifrost Admin/username";
                path = "/var/run/bifrost-admin-username";
                mode = "0400";
                owner = "monkey";
                group = "staff";
                services = ["com.bifrost.service"];
              };
              bifrostAdminPassword = {
                reference = "Bifrost Admin/password";
                path = "/var/run/bifrost-admin-password";
                mode = "0400";
                owner = "monkey";
                group = "staff";
                services = ["com.bifrost.service"];
              };
              bifrostSetupToken = {
                reference = "Bifrost Setup Token/credential";
                path = "/var/run/bifrost-setup-token";
                mode = "0400";
                owner = "monkey";
                group = "staff";
                services = ["com.bifrost.service"];
              };
              bifrostOpenChamberApiKey = {
                reference = "Bifrost OpenChamber API Key/credential";
                path = "/var/run/bifrost-openchamber-api-key";
                mode = "0400";
                owner = "monkey";
                group = "staff";
                services = ["com.bifrost.service"];
              };
              bifrostZeroApiKey = {
                reference = "Bifrost Zero API Key/credential";
                path = "/var/run/bifrost-zero-api-key";
                mode = "0400";
                owner = "monkey";
                group = "staff";
                services = ["com.bifrost.service"];
              };
            };
          };
          ssh.enable = true;
          tailscale.enable = false;
          collector.destinationHostname = "drlight";
          vector = {
            enable = true;
            hostLabel = "MegamanX";
            logGlobs = [
              "/tmp/*.log"
              "/Users/monkey/Library/Logs/omlx/*.log"
              "/Users/monkey/.omlx/logs/*.log"
            ];
          };

          omlx = {
            enable = true;
            server = {
              host = "127.0.0.1";
              port = 8300;
            };
            logLevel = "info";
            memoryGuardGb = 96;
            maxConcurrentRequests = 4;
            hotCacheMaxSize = "20GB";
          };

          pi = {
            opencodeGoOnePasswordItem = "OpenCode Service Account - MegamanX/credential";
            jevOnePasswordItem = "OpenCode Service Account - MegamanX/credential";
            settings = {
              defaultProvider = "opencode-go";
            };
          };
          llmClient = {
            serverHost = "127.0.0.1";
            serverPort = "8081";
          };

          bifrost = {
            enable = true;
            host = "0.0.0.0";
            logLevel = "info";
            auth = {
              enable = true;
              disableAuthOnInference = true;
              adminUsernameFile = "/var/run/bifrost-admin-username";
              adminPasswordFile = "/var/run/bifrost-admin-password";
              setupTokenFile = "/var/run/bifrost-setup-token";
              virtualKey = {
                id = "openchamber";
                name = "OpenChamber";
                valueFile = "/var/run/bifrost-openchamber-api-key";
                providers = ["omlx" "opencode-go"];
              };
              additionalVirtualKeys.zero = {
                id = "zero-opencode";
                name = "Zero OpenCode";
                valueFile = "/var/run/bifrost-zero-api-key";
                providers = ["omlx" "opencode-go"];
              };
            };
            modelMetadata."omlx/qwen4-35b-a3b" = {
              contextLength = 128000;
              maxOutputTokens = 30720;
            };
            upstreams = {
              omlx = {
                url = "http://localhost:8300";
                type = "anthropic";
                requestTimeout = 1800;
                streamIdleTimeoutInSeconds = 1800;
                maxRetries = 3;
                models = [
                  "mlx-community--GLM-4.7-Flash-4bit"
                  "mlx-community--Qwen3.5-27B-Claude-4.6-Opus-Distilled-MLX-4bit"
                  "mlx-community--Qwen3.5-9B-OptiQ-4bit"
                  "mlx-community--Qwen3.6-27B-4bit"
                  "mlx-community--Qwen3.6-35B-A3B-4bit"
                  "mlx-community--Qwen3.6-35B-A3B-8bit"
                  "mlx-community--Qwen3.6-35B-A3B-OptiQ-4bit"
                  "mlx-community--Qwen4-35B-A3B-4bit"
                  "mlx-community--gemma-4-12B-4bit"
                  "mlx-community--gemma-4-12B-it-4bit"
                  "mlx-community--gemma-4-12B-it-OptiQ-4bit"
                  "mlx-community--gemma-4-12B-it-qat-4bit"
                  "mlx-community--gemma-4-31B-it-OptiQ-4bit"
                  "mlx-community--gemma-4-31b-it-4bit"
                  "mlx-community--gemma-4-e4b-it-4bit"
                  "mlx-community--gemma-4-e4b-it-OptiQ-4bit"
                  "qwen4-35b-a3b"
                ];
              };
              opencode-go = {
                url = "https://opencode.ai/zen/go";
                type = "opencode-go";
                apiKeyFile = ".pi/agent/secrets/opencode-go-apikey";
              };
            };
          };

          searxng.enable = true;
          caddy.enable = true;
        };
    };
  };
  generatedCatalog = import ./load-generated-catalog.nix {
    directory = generatedDirectory;
    inherit darwinMachine nixosMachine;
    existingCatalog = handMaintainedCatalog;
  };
in
  handMaintainedCatalog // generatedCatalog
