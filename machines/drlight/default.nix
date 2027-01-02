{
  config,
  lib,
  pkgs,
  mkUser,
  ...
}: let
  sshPublicKey = import ../../library/ssh-public-key.nix;
in {
  # Machines requires root SSH for transactional installation/deployment. Keep
  # it key-only and limited to the same approved public key.
  users.users.root.openssh.authorizedKeys.keys = [sshPublicKey];
  services.openssh.settings.PermitRootLogin = lib.mkForce "prohibit-password";
  services.openssh.settings.PasswordAuthentication = false;

  # Preserve the ZFS pool owner's host ID while drlight takes over from zero.
  networking.hostId = "0badc0de";
  boot.zfs.forceImportRoot = false;
  boot.zfs.forceImportAll = false;

  services.prometheus.exporters.node.enabledCollectors = ["systemd"];
  services.prometheus.rules = [
    (builtins.toJSON {
      groups = [
        {
          name = "orca-service-health";
          rules = [
            {
              alert = "OrcaServiceDown";
              expr = ''node_systemd_unit_state{job="node",name="orca.service",state="active"} == 0'';
              for = "2m";
              labels.severity = "critical";
              annotations = {
                summary = "Orca service is not active on Drlight";
                description = "The Orca systemd service has been inactive for at least two minutes. Inspect its journal with journalctl -u orca.service.";
              };
            }
          ];
        }
      ];
    })
  ];

  # Drlight is the Tailscale gateway. Keep tailnet-only service ports
  # reachable from the physical home LAN without opening them globally.
  networking.firewall.interfaces.eno1 = {
    allowedTCPPorts = [
      53
      config.myConfig.loki.port
      config.services.radarr.settings.server.port
      config.services.sonarr.settings.server.port
      config.services.lidarr.settings.server.port
      config.services.bazarr.settings.general.port
      config.services.mylar3.port
      config.services.seerr.port
      config.myConfig.nodeExporter.port
    ];
    allowedUDPPorts = [53];
  };

  # Disko provisions the Patriot OS disk and Samsung NVMe cache. The existing
  # media ZFS mirror remains outside the Disko layout.

  # Opnix's secret service already resolves changed values and restarts their
  # dependents. Its output-directory watcher launches a duplicate resolver.
  systemd.paths.opnix-secrets-watcher.enable = lib.mkForce false;

  systemd.services.openchamber = {
    after = ["opnix-secrets.service"];
    requires = ["opnix-secrets.service"];
    # OpenChamber needs its private config file, but discovery must still load
    # the Nix-managed user config for providers and plugins.
    environment.OPENCODE_CONFIG_DIR = lib.mkForce "/home/monkey/.config/opencode";
    environment.OPENCODE_CONFIG = lib.mkForce "/var/lib/openchamber/opencode.json";
    serviceConfig = {
      StateDirectory = "openchamber";
      StateDirectoryMode = "0700";
    };
    unitConfig.ConditionPathExists = "/run/secrets/openchamber-ui-password";
  };

  services.openchamber = {
    enable = true;
    user = "monkey";
    host = "127.0.0.1";
    port = 3001;
    uiPasswordFile = "/run/secrets/openchamber-ui-password";
  };

  myConfig =
    mkUser "monkey" "me@willweaver.dev"
    // {
      orca.enable = true;
      orca.dataDirectory = "/var/lib/orca";
      roles.developer.enable = true;
      roles.opencode.enable = true;
      roles.pi.enable = true;
      orca.grafanaDashboardPanels = [
        {
          id = 5;
          title = "Orca service logs";
          type = "logs";
          gridPos = {
            h = 8;
            w = 12;
            x = 0;
            y = 16;
          };
          targets = [
            {
              datasource = {
                type = "loki";
                uid = "P8E80F9AEF21F6940";
              };
              expr = ''{host="drlight",service=~"orca.*"}'';
            }
          ];
        }
      ];
      llmClient = {
        serverHost = "megamanx";
        serverPort = "8081";
      };
      opencode.providers = lib.mkForce {
        local-bifrost = {
          name = "MegamanX Bifrost";
          package = "@opencode/ai/providers/openai-compatible";
          baseURL = "http://megamanx:8081/v1";
          models."omlx/qwen4-35b-a3b".name = "Qwen4 35B A3B (oMLX)";
          dynamicModels = true;
          modelDiscoveryCacheTtlSeconds = 900;
          onePasswordItem = "Bifrost OpenChamber API Key/credential";
        };
      };
      pi = {
        package = pkgs.pi-coding-agent-1_2;
        plugins = lib.mkForce [];
        npmPackages = lib.mkForce {};
        extensions.oppi = builtins.readFile (pkgs.fetchurl {
          url = "https://raw.githubusercontent.com/huggingface/oppi/a0b6218741197373a83c87981de69a843e88bc2b/extension/oppi.ts";
          hash = "sha256-eBfFFmjG4jfDMrJSdpzAJnZ8h6h0O/Qag1RkwURToac=";
        });
        settings = {
          defaultProvider = "bifrost";
          defaultModel = "omlx/qwen4-35b-a3b";
          defaultThinkingLevel = "high";
          extensions = ["./extensions/oppi.ts"];
        };
        models.bifrost = lib.mkForce {
          name = "Qwen4 35B A3B (MegamanX oMLX)";
          provider = "openai";
          modelId = "omlx/qwen4-35b-a3b";
          baseUrl = "http://megamanx:8081/v1";
          onePasswordItem = "Bifrost OpenChamber API Key/credential";
          reasoning = true;
          compat = {
            supportsDeveloperRole = false;
            supportsReasoningEffort = true;
            supportsUsageInStreaming = true;
          };
        };
      };
      nodeExporter.openFirewallInterfaces = ["tailscale0" "eno1"];
      ultraMediaDownloadStage = {
        enable = true;
        spaceGuard = {
          enable = true;
          pauseAtBytes = 3800000000000;
          resumeBelowBytes = 3500000000000;
        };
        cleanup = {
          enable = true;
          privateTrackerRatioProtection.enable = false;
          minCompletionAgeHours = 24;
          minTorrentRatio = 1.0;
        };
        remoteDisk = {
          enable = true;
          capacityBytes = 4000000000000;
          warningThresholdBytes = 3000000000000;
        };
      };
      collector.destinationHostname = "localhost";
      caddy = {
        enable = true;
        cloudflareApiTokenPath = "/run/secrets/cloudflare-api-token";
        apps.jellyfin = {
          host = "jellyfin.home.buildingbananas.com";
          upstream = "http://127.0.0.1:8096";
          homepage = {
            title = "Jellyfin";
            group = "Media";
            description = "Media server";
          };
        };
        apps.seerr = {
          host = "seerr.home.buildingbananas.com";
          upstream = "http://127.0.0.1:5055";
          homepage = {
            title = "Seerr";
            group = "Media Management";
            description = "Movie and TV request portal";
          };
        };
        apps.grafana = {
          host = "grafana.home.buildingbananas.com";
          upstream = "http://127.0.0.1:3000";
          homepage = {
            enable = config.services.grafana.enable;
            title = "Grafana";
            group = "Monitoring";
            description = "System monitoring";
            widgets = [
              {
                type = "grafana";
                version = 2;
                url = "http://127.0.0.1:3000";
                username = "{{HOMEPAGE_FILE_GRAFANA_USERNAME}}";
                password = "{{HOMEPAGE_FILE_GRAFANA_PASSWORD}}";
              }
            ];
          };
        };
        apps.openchamber = {
          host = "openchamber.home.buildingbananas.com";
          upstream = "http://127.0.0.1:3001";
          flushInterval = -1;
          homepage = {
            title = "OpenChamber";
            group = "Development";
            description = "Remote coding workspace";
          };
        };
        apps.orca = {
          host = "orca.home.buildingbananas.com";
          upstream = "http://127.0.0.1:${toString config.myConfig.orca.port}";
          flushInterval = -1;
          homepage = {
            title = "Orca";
            group = "Development";
            description = "Remote coding workspace";
          };
        };
        # TODO: Add remote seed-box routes when that integration is ready.
        apps.dashboard = {
          host = "dashboard.home.buildingbananas.com";
          upstream = "http://127.0.0.1:8082";
          homepage.enable = false;
        };
        apps.radarr = {
          host = "radarr.home.buildingbananas.com";
          upstream = "http://127.0.0.1:${toString config.services.radarr.settings.server.port}";
          homepage = {
            title = "Radarr";
            group = "Media Management";
            description = "Movie library manager";
          };
        };
        apps.sonarr = {
          host = "sonarr.home.buildingbananas.com";
          upstream = "http://127.0.0.1:${toString config.services.sonarr.settings.server.port}";
          homepage = {
            title = "Sonarr";
            group = "Media Management";
            description = "TV series library manager";
          };
        };
        apps.lidarr = {
          host = "lidarr.home.buildingbananas.com";
          upstream = "http://127.0.0.1:${toString config.services.lidarr.settings.server.port}";
          homepage = {
            title = "Lidarr";
            group = "Media Management";
            description = "Music library manager";
          };
        };
        apps.mylar3 = {
          host = "mylar.home.buildingbananas.com";
          upstream = "http://127.0.0.1:${toString config.services.mylar3.port}";
          homepage = {
            title = "Mylar3";
            group = "Media Management";
            description = "Comic book library manager";
          };
        };
        apps.bazarr = {
          host = "bazarr.home.buildingbananas.com";
          upstream = "http://127.0.0.1:${toString config.services.bazarr.settings.general.port}";
          homepage = {
            title = "Bazarr";
            group = "Media Management";
            description = "Subtitle manager";
          };
        };
      };
      onepassword = {
        enable = true;
        defaultVault = "Opnix";
        secrets = {
          cloudflareApiToken = {
            reference = "Cloudflare DNS API Token/credential";
            path = "/run/secrets/cloudflare-api-token";
            mode = "0400";
            owner = "root";
            group = "root";
            services = ["caddy-cloudflare-env" "caddy"];
          };
          openchamberUiPassword = {
            reference = "OpenChamber UI Password/password";
            path = "/run/secrets/openchamber-ui-password";
            mode = "0400";
            owner = "root";
            group = "root";
            services = ["openchamber"];
          };
        };
        secrets.jellyfinDiscordWebhook = {
          reference = "Jellyfin Discord Webhook/url";
          path = "/run/secrets/jellyfin-discord-webhook";
          mode = "0440";
          owner = "root";
          group = "media-auth-jellyfin";
          services = ["jellyfin-discord-webhook-config-sync"];
        };
      };
    };
}
