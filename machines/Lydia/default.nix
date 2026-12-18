{
  inputs,
  lib,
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

      # Token authentication via environment file path
      environment.OPENCLAW_GATEWAY_TOKEN = "/var/run/openclaw-gateway-token";

      # Gateway configuration
      config = {
        gateway = {
          # Bind to all interfaces on the local network (Tailscale deferred)
          bind = "lan";

          # Tailscale Serve exposure is deferred until the tailnet is set up
          tailscale = {
            mode = "off";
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

          # Allow the Control UI to be reached from the LAN hostname
          controlUi = {
            allowedOrigins = [
              "http://lydia.home.buildingbananas.com:18789"
              "http://localhost:18789"
              "http://127.0.0.1:18789"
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
