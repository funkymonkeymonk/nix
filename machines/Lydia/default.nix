{
  inputs,
  lib,
  pkgs,
  ...
}: {
  # Target system: aarch64-darwin
  imports = [
    ../../library/archetypes/workstation-darwin.nix
  ];

  system.stateVersion = 4;
  system.primaryUser = "monkey";
  myConfig.users = lib.mkDefault [
    {
      name = "monkey";
      fullName = "monkey";
      email = "me@willweaver.dev";
    }
  ];

  # Keep normal SSH access available for remote deployment and recovery.
  myConfig.ssh.enable = true;

  myConfig.roles."developer".enable = true;
  myConfig.roles."desktop".enable = true;
  myConfig.roles."workstation".enable = true;
  myConfig.roles."agent-skills".enable = true;
  myConfig.roles."pi".enable = true;

  # Enable Tailscale with deployment-generated OAuth authentication
  myConfig.tailscale.enable = true;
  myConfig.tailscale.authKeyTags = ["tag:home-lab"];

  launchd.daemons.nix-auto-upgrade = {
    serviceConfig = {
      ProgramArguments = [
        "${inputs.nix-darwin.packages.aarch64-darwin.darwin-rebuild}/bin/darwin-rebuild"
        "switch"
        "--flake"
        "github:funkymonkeymonk/nix#Lydia"
      ];
      StartCalendarInterval = {
        Hour = 2;
        Minute = 0;
      };
      StandardOutPath = "/var/log/nix-auto-upgrade.log";
      StandardErrorPath = "/var/log/nix-auto-upgrade.log";
    };
  };

  # OpenClaw gateway configuration for the user environment
  home-manager.users.monkey = {
    programs.openclaw = {
      enable = true;
      installApp = false;
      launchd.enable = true;
      launchd.label = "com.steipete.openclaw.gateway";
      runtimePlugins = ["discord"];
      runtimePackages = [pkgs.tailscale];

      # Token authentication via environment file path
      environment = {
        OPENCLAW_GATEWAY_TOKEN = "/var/run/openclaw-gateway-token";
        DISCORD_BOT_TOKEN = "/var/run/discord-bot-token";
      };

      # OpenClaw configuration
      config = {
        # Model provider: Local Bifrost on MegamanX.
        # Bifrost is a custom (non-bundled) provider, so OpenClaw requires it
        # to declare its models explicitly. Each entry needs an `id` and `name`.
        models = {
          providers = {
            local-bifrost = {
              api = "openai-completions";
              baseUrl = "http://megamanx:8081/v1";
              auth = "none";
              models = [
                {
                  id = "qwen4-35b-a3b";
                  name = "Qwen4 35B A3B";
                }
                {
                  id = "jev-1.13";
                  name = "Jev 1.13";
                }
              ];
            };
          };
        };

        # Discord channel configuration
        channels = {
          discord = {
            enabled = true;
            token = {
              source = "env";
              provider = "default";
              id = "DISCORD_BOT_TOKEN";
            };
          };
        };

        # MCP servers give the agents Todoist and Home Assistant tools.
        # Both are hosted OAuth servers; sign in on Lydia with
        # `openclaw mcp login todoist` / `openclaw mcp login homeassistant`.
        mcp = {
          servers = {
            todoist = {
              url = "https://ai.todoist.net/mcp";
              transport = "streamable-http";
              enabled = true;
              auth = "oauth";
            };
            homeassistant = {
              url = "https://twcx58h21p9f5s96yhlrnp4tt9b7y0l1.ui.nabu.casa/api/mcp";
              transport = "streamable-http";
              enabled = true;
              auth = "oauth";
            };
          };
        };

        # Agent configuration
        agents = {
          defaults = {
            model = "local-bifrost/qwen4-35b-a3b";
            decisionModel = "local-bifrost/jev-1.13";
          };
          entries = {
            main = {
              identity = {
                name = "Wadsworth";
              };
            };
          };
        };

        # Gateway configuration
        gateway = {
          # Bind to the LAN so plain HTTP clients on the local network can
          # reach the gateway; token auth still required.
          bind = "lan";

          # Tailscale Serve exposure for tailnet HTTPS access
          tailscale = {
            mode = "serve";
          };

          # Token authentication via env var pointing to the secret file
          auth = {
            mode = "token";
            token = {
              source = "env";
              provider = "default";
              id = "OPENCLAW_GATEWAY_TOKEN";
            };
          };

          # Allow the Control UI to be reached from the tailnet hostname
          controlUi = {
            allowedOrigins = [
              "https://lydia.home.buildingbananas.com:18789"
              "https://localhost:18789"
              "https://127.0.0.1:18789"
            ];
          };
        };
      };
    };
  };

  # Enable onepassword-secrets service to fetch the gateway token
  services.onepassword-secrets = {
    enable = true;
    secrets.openclawGatewayToken = {
      reference = "op://Opnix/OpenClaw Gateway Token/credential";
      path = "/var/run/openclaw-gateway-token";
      mode = "0400";
      owner = "monkey";
      group = "staff";
      services = ["com.steipete.openclaw.gateway"];
    };
  };
}
