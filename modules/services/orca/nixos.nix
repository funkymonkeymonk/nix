{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.myConfig.orca;
in {
  options.myConfig.orca = {
    enable = lib.mkEnableOption "Orca headless remote coding server";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ../../../packages/orca-server {};
      description = "Pinned Orca server-only Linux package.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 6768;
      description = "Orca Remote Server TCP port.";
    };

    publicUrl = lib.mkOption {
      type = lib.types.str;
      default = "https://orca.home.buildingbananas.com";
      description = "Private HTTPS URL advertised by Orca for its browser client and websocket endpoint.";
    };

    dataDirectory = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/orca";
      description = "Persistent Orca server profile directory.";
    };

    grafanaDashboardPanels = lib.mkOption {
      type = lib.types.listOf lib.types.attrs;
      default = [];
      description = "Additional panels contributed to Drlight's Grafana system overview dashboard.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [cfg.package];

    home-manager.users.monkey.home.file.".orca/settings.json".text = builtins.toJSON {
      "agents.defaultAgent" = "pi";
      "agents.openAs" = "terminal";
    };

    # Orca and OpenChamber share the same user and provider configuration.
    systemd.services.orca = {
      description = "Orca headless remote coding server";
      wantedBy = ["multi-user.target"];
      wants = ["network-online.target" "tailscaled.service"];
      path = [pkgs.bashInteractive pkgs.git pkgs.openssh pkgs.nodejs_24 pkgs.rtk pkgs._1password-cli];
      requires = ["opnix-secrets.service"];
      after = ["network-online.target" "tailscaled.service" "opnix-secrets.service"];
      restartTriggers = [cfg.package];
      serviceConfig = {
        Type = "simple";
        User = "monkey";
        Group = "users";
        StateDirectory = "orca";
        StateDirectoryMode = "0700";
        WorkingDirectory = cfg.dataDirectory;
        Environment = [
          "HOME=/home/monkey"
          "ORCA_USER_DATA_PATH=${cfg.dataDirectory}/profile"
          "ORCA_TERMINAL_MEMORY_MAX=16G"
          "ORCA_TERMINAL_MEMORY_SWAP_MAX=0"
        ];
        ExecStart = "${cfg.package}/bin/orca-ide serve --supervise --no-pairing --bind 127.0.0.1 --port ${toString cfg.port} --pairing-address ${cfg.publicUrl}";
        Restart = "on-failure";
        RestartSec = "10s";
        UMask = "0077";
      };
    };

    # Orca listens only on loopback; Caddy is the only network ingress.
  };
}
