# Zero - Gaming/desktop NixOS machine (NVMe + AMD CPU/GPU)
{
  config,
  pkgs,
  lib,
  mkUser,
  inputs,
  modulesPath,
  ...
}: let
  sshPublicKey = import ../../library/ssh-public-key.nix;
  sshKeyRegistry = import ../../library/ssh-key-registry.nix;
  nixBuilderKeys =
    map
    (clientName: sshKeyRegistry.clients.${clientName}.publicKey)
    (builtins.filter (clientName: clientName != "zero") sshKeyRegistry.clientNames);
in {
  # Key-only root SSH access, same approved key as the other desktop targets.
  users.users.root.openssh.authorizedKeys.keys = [sshPublicKey];

  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
  ];

  system.stateVersion = "25.05";

  fileSystems."/mnt/steam" = {
    device = "/dev/disk/by-label/SteamLibrary";
    fsType = "ext4";
    options = ["nofail"];
  };

  systemd.tmpfiles.rules = [
    "d /mnt/steam 0775 monkey users -"
    "z /mnt/steam 0775 monkey users -"
  ];

  users.groups.nixbuilder = {};
  users.users.nixbuilder = {
    isSystemUser = true;
    group = "nixbuilder";
    home = "/var/empty";
    shell = pkgs.bashInteractive;
    createHome = false;
    openssh.authorizedKeys.keys = nixBuilderKeys;
  };

  nix.settings.trusted-users = ["root" "monkey" "nixbuilder"];

  services.openssh.extraConfig = lib.mkAfter ''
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

  myConfig =
    mkUser "monkey" "me@willweaver.dev"
    // {
      autoUpgrade.flakeUrl = "github:funkymonkeymonk/nix#zero";
      roles = {
        developer.enable = true;
        desktop.enable = true;
        opencode.enable = true;
        pi.enable = true;
      };
      desktop = {
        enable = true;
        autoLoginUser = "monkey";
      };
      gaming.enable = true;
      streaming.enable = true;
      caddy = {
        enable = true;
        cloudflareApiTokenPath = "/run/secrets/cloudflare-api-token";
        apps.sunshine = {
          host = "sunshine.home.buildingbananas.com";
          upstream = "https://127.0.0.1:47990";
          upstreamTlsSkipVerify = true;
        };
      };
      onepassword = {
        enable = true;
        defaultVault = "Opnix";
        secrets.sunshinePassword = {
          reference = "Sunshine/password";
          path = "/var/lib/opnix/secrets/sunshinePassword";
          mode = "0400";
          owner = "monkey";
          group = "users";
          services = ["sunshine-user-restart"];
        };
        secrets.cloudflareApiToken = {
          reference = "Cloudflare DNS API Token/credential";
          path = "/run/secrets/cloudflare-api-token";
          mode = "0400";
          owner = "root";
          group = "root";
          services = ["caddy-cloudflare-env" "caddy"];
        };
      };

      # Route OpenCode through MegamanX's authenticated Bifrost gateway.
      opencode = {
        model = "megamanx-bifrost/opencode-go/gpt-6-luna";
        providers = lib.mkForce {
          megamanx-bifrost = {
            name = "MegamanX Bifrost";
            package = "@opencode/ai/providers/openai-compatible";
            baseURL = "http://megamanx:8081/v1";
            onePasswordItem = "Bifrost Zero API Key/credential";
            models."opencode-go/gpt-6-luna".name = "GPT-6 Luna";
            models."omlx/mlx-community--GLM-4.7-Flash-4bit".name = "GLM-4.7 Flash 4bit";
            models."omlx/mlx-community--Qwen3.5-27B-Claude-4.6-Opus-Distilled-MLX-4bit".name = "Qwen3.5 27B Claude Opus Distilled 4bit";
            models."omlx/mlx-community--Qwen3.5-9B-OptiQ-4bit".name = "Qwen3.5 9B OptiQ 4bit";
            models."omlx/mlx-community--Qwen3.6-27B-4bit".name = "Qwen3.6 27B 4bit";
            models."omlx/mlx-community--Qwen3.6-35B-A3B-4bit".name = "Qwen3.6 35B A3B 4bit";
            models."omlx/mlx-community--Qwen3.6-35B-A3B-8bit".name = "Qwen3.6 35B A3B 8bit";
            models."omlx/mlx-community--Qwen3.6-35B-A3B-OptiQ-4bit".name = "Qwen3.6 35B A3B OptiQ 4bit";
            models."omlx/mlx-community--Qwen3.8-27B-4bit".name = "Qwen3.8 27B 4bit";
            models."omlx/mlx-community--gemma-4-12B-4bit".name = "Gemma 4 12B 4bit";
            models."omlx/mlx-community--gemma-4-12B-it-4bit".name = "Gemma 4 12B IT 4bit";
            models."omlx/mlx-community--gemma-4-12B-it-OptiQ-4bit".name = "Gemma 4 12B IT OptiQ 4bit";
            models."omlx/mlx-community--gemma-4-12B-it-qat-4bit".name = "Gemma 4 12B IT QAT 4bit";
            models."omlx/mlx-community--gemma-4-31B-it-OptiQ-4bit".name = "Gemma 4 31B IT OptiQ 4bit";
            models."omlx/mlx-community--gemma-4-31b-it-4bit".name = "Gemma 4 31B IT 4bit";
            models."omlx/mlx-community--gemma-4-e4b-it-4bit".name = "Gemma 4 E4B IT 4bit";
            models."omlx/mlx-community--gemma-4-e4b-it-OptiQ-4bit".name = "Gemma 4 E4B IT OptiQ 4bit";
            models."omlx/qwen3.8-27b".name = "Qwen3.8 27B";
          };
        };
      };

      # Mirror MegamanX's pi setup, minus the local oMLX/Bifrost model.
      pi = {
        pluginsSource = inputs.pi-plugins.outPath or null;
        opencodeGoOnePasswordItem = "OpenCode Service Account - Zero/credential";
        jevOnePasswordItem = "OpenCode Service Account - Zero/credential";
        npmPackages = {
          "pi-web-access" = "^0.10.7";
          "pi-subagents" = "^0.33.1";
        };

        settings = {
          theme = "dark";
          defaultProvider = "opencode-go";
          editor = {
            vimMode = true;
          };
          compaction = {
            enabled = true;
            reserveTokens = 24576;
            keepRecentTokens = 16000;
          };
          retry = {
            enabled = true;
            maxRetries = 5;
            baseDelayMs = 3000;
            provider = {
              timeoutMs = 600000;
              maxRetries = 0;
              maxRetryDelayMs = 60000;
            };
          };
          httpIdleTimeoutMs = 300000;
        };

        agentsMd = ''
          # Global Agent Instructions

          This is a Nix-managed system. When working with Nix configurations:
          - Always run `devenv tasks run check:lint` before committing
          - Use the existing module patterns in modules/
          - Follow the conventional commit style
        '';

        # OpenCode Go falls back to OpenCode Zen, so a single provider + key
        # covers both. Keep the role's Bifrost model available to Pi.
        models = {
          "opencode-go" = {
            name = "OpenCode Go";
            provider = "opencode-go";
            modelId = "";
            onePasswordItem = "OpenCode Go API/credential";
          };
        };

        prompts.review = ''
          Review this code for:
          1. Bugs and logic errors
          2. Security issues
          3. Performance problems
          4. Nix best practices (if applicable)

          Provide specific suggestions with line numbers.
        '';
      };
    };

  networking = {
    hostId = lib.mkDefault "0badc0de";
    networkmanager.enable = true;
    firewall.enable = true;
  };

  time.timeZone = "America/New_York";

  environment.systemPackages = with pkgs; [
    discord

    # Hardware-specific packages for connected peripherals
    liquidctl # Corsair H100i RGB PRO XT AIO cooling control
    openrgb # IT8297 RGB LED controller on motherboard
    openrazer-daemon # Razer Naga Trinity mouse (driver userspace)
    polychromatic # GUI for openrazer device management
    nvme-cli # Samsung NVMe SSD diagnostics
    smartmontools # Drive health monitoring
    v4l-utils # Logitech C920 webcam (v4l2-ctl)
    amdgpu_top # AMD GPU monitoring
    libva-utils # AMD GPU VA-API diagnostics (vainfo)
    vulkan-tools # AMD GPU Vulkan diagnostics (vulkaninfo)
    pciutils # Hardware debug (lspci)
    usbutils # Hardware debug (lsusb)
  ];

  # Razer Naga Trinity mouse support (udev rules + userspace daemon)
  hardware.openrazer = {
    enable = true;
    users = ["monkey"];
  };

  # Hardware: NVMe, AMD CPU/GPU
  boot.initrd.availableKernelModules = [
    "nvme"
    "xhci_pci"
    "ahci"
    "usbhid"
    "usb_storage"
    "sd_mod"
  ];
  boot.initrd.kernelModules = ["amdgpu"];
  services.xserver.videoDrivers = ["amdgpu"];
  hardware.cpu.amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;

  # Disable sleep/hibernate (always-on machine)
  systemd.sleep.settings.Sleep = {
    AllowSuspend = false;
    AllowHibernation = false;
    AllowHybridSleep = false;
    AllowSuspendThenHibernate = false;
  };
}
