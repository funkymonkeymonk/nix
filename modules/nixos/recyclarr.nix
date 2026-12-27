{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit
    (lib)
    mkEnableOption
    mkOption
    types
    ;

  cfg = config.myConfig.mediaManagement.recyclarr;

  stateDir = "/var/lib/recyclarr";
  apiKeyDirectory = "/run/media-app-api-keys";

  # YAML generator that preserves custom tags like !env_var.
  # pkgs.formats.yaml cannot preserve custom YAML tags, so we use yq-go.
  yamlGenerator = {preserved-tags ? []}: let
    selectors =
      lib.strings.concatStringsSep "|"
      (
        builtins.map
        (
          x: ''
            with((.. | select(kind == "scalar") | select(tag == "!!str") | select(test("^!${x} .*")))
            | . = sub("!${x} ", "") | . tag="!${x}")
          ''
        )
        preserved-tags
      );
  in {
    generate = name: value:
      pkgs.callPackage
      (
        {
          runCommand,
          yq-go,
        }:
          runCommand name
          {
            nativeBuildInputs = [yq-go];
            value = builtins.toJSON value;
            passAsFile = ["value"];
            preferLocalBuild = true;
          }
          ''
            yq '${selectors}' "$valuePath" -o yaml > $out
          ''
      )
      {};

    type = let
      baseType = lib.types.oneOf [
        lib.types.bool
        lib.types.int
        lib.types.float
        lib.types.str
        (lib.types.attrsOf valueType)
        (lib.types.listOf valueType)
      ];
      valueType =
        (lib.types.nullOr baseType)
        // {
          description = "Yaml value";
        };
    in
      valueType;
  };

  format = yamlGenerator {
    preserved-tags = ["env_var"];
  };

  # Generate configuration file from Nix attribute set
  generatedConfigFile = format.generate "recyclarr-config.yml" cfg.configuration;

  # Determine which config file to use
  effectiveConfigFile =
    if cfg.configFile != null
    then cfg.configFile
    else generatedConfigFile;

  # Build the env file contents from the API key files
  # These are the same key files used by the media reconciliation scripts
  envFileScript =
    pkgs.writeShellScript "recyclarr-setup"
    ''
      set -euo pipefail

      # Create the state directory if it doesn't exist
      install -d -m 0750 -o '${cfg.user}' -g '${cfg.group}' '${stateDir}'

      # Start with an empty env file
      : > '${stateDir}/env'

      # Build the env file from the API key files
      ${lib.optionalString (config.services.radarr.enable or false) ''
        printf 'RADARR_API_KEY=' >> '${stateDir}/env'
        cat '${apiKeyDirectory}/radarr' >> '${stateDir}/env'
      ''}
      ${lib.optionalString (config.services.sonarr.enable or false) ''
        printf 'SONARR_API_KEY=' >> '${stateDir}/env'
        cat '${apiKeyDirectory}/sonarr' >> '${stateDir}/env'
      ''}
      ${lib.optionalString (config.services.lidarr.enable or false) ''
        printf 'LIDARR_API_KEY=' >> '${stateDir}/env'
        cat '${apiKeyDirectory}/lidarr' >> '${stateDir}/env'
      ''}

      # Set permissions on the env file
      chmod 0600 '${stateDir}/env'
    '';
in {
  options.myConfig.mediaManagement.recyclarr = mkOption {
    type = types.submodule {
      options = {
        enable = mkEnableOption "Recyclarr synchronization with arr applications";

        package = mkOption {
          type = types.package;
          description = "The Recyclarr package to use.";
          default = pkgs.recyclarr;
          defaultText = lib.literalExpression "pkgs.recyclarr";
        };

        configFile = mkOption {
          type = types.nullOr types.path;
          default = null;
          description = ''
            Path to a Recyclarr YAML configuration file. See the
            [official configuration reference](https://recyclarr.dev/reference/configuration/)
            for details.

            The API keys for Sonarr, Radarr, and Lidarr can be referenced using
            environment variables (with the string "!env_var SONARR_API_KEY").

            Note: You cannot set both `configFile` and `configuration` options.
          '';
          example = "/etc/recyclarr/config.yml";
        };

        configuration = mkOption {
          type = types.nullOr format.type;
          default = null;
          example = lib.literalExpression ''
            {
              sonarr = {
                main = {
                  base_url = "http://localhost:8989";
                  api_key = "!env_var SONARR_API_KEY";
                  quality_profiles = {
                    HD-1080p = {
                      items = [
                        {
                          name = "WEB-1080p";
                          enable = true;
                        }
                      ];
                    };
                  };
                  custom_formats = [
                    {
                      trash_ids = ["85c61753df5da1fb2aab6f2a47426b09"];
                      assign_scores_to = [
                        {
                          name = "HD-1080p";
                          score = 0;
                        }
                      ];
                    }
                  ];
                };
              };
              radarr = {
                main = {
                  base_url = "http://localhost:7878";
                  api_key = "!env_var RADARR_API_KEY";
                  quality_profiles = {
                    HD-1080p = {
                      items = [
                        {
                          name = "WEB-1080p";
                          enable = true;
                        }
                      ];
                    };
                  };
                };
              };
            }
          '';
          description = ''
            Recyclarr YAML configuration as a Nix attribute set.

            For detailed configuration options and examples, see the
            [official configuration reference](https://recyclarr.dev/reference/configuration/).

            The API keys for Sonarr, Radarr, and Lidarr can be referenced using
            environment variables (with the string "!env_var SONARR_API_KEY").

            Note: You cannot set both `configFile` and `configuration` options.
          '';
        };

        schedule = mkOption {
          type = types.str;
          default = "daily";
          description = "When to run Recyclarr in systemd calendar format (e.g., 'daily', 'hourly', '0 */6 *:00').";
          example = "hourly";
        };

        user = mkOption {
          type = types.str;
          default = "recyclarr";
          description = "User account under which Recyclarr runs.";
        };

        group = mkOption {
          type = types.str;
          default = "recyclarr";
          description = "Group under which Recyclarr runs.";
        };
      };
    };
    default = {};
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = (cfg.configFile != null) != (cfg.configuration != null);
        message = ''
          Either myConfig.mediaManagement.recyclarr.configFile or
          myConfig.mediaManagement.recyclarr.configuration must be set, but not both.
        '';
      }
    ];

    # Create system user and group
    users.users = lib.mkIf (cfg.user == "recyclarr") {
      recyclarr = {
        isSystemUser = true;
        description = "Recyclarr service account";
        home = stateDir;
        createHome = true;
        group = cfg.group;
        extraGroups =
          (lib.optional (config.services.radarr.enable or false) "radarr-api")
          ++ (lib.optional (config.services.sonarr.enable or false) "sonarr-api")
          ++ (lib.optional (config.services.lidarr.enable or false) "lidarr-api");
      };
    };

    users.groups = lib.mkIf (cfg.group == "recyclarr") {
      recyclarr = {};
    };

    # Setup service that builds the env file from API keys
    systemd.services.recyclarr-setup = {
      description = "Setup Recyclarr environment";
      requiredBy = ["recyclarr.service"];
      before = ["recyclarr.service"];
      requires =
        (lib.optional (config.services.radarr.enable or false) "radarr-media-api-key.service")
        ++ (lib.optional (config.services.sonarr.enable or false) "sonarr-media-api-key.service")
        ++ (lib.optional (config.services.lidarr.enable or false) "lidarr-media-api-key.service");
      after =
        (lib.optional (config.services.radarr.enable or false) "radarr-media-api-key.service")
        ++ (lib.optional (config.services.sonarr.enable or false) "sonarr-media-api-key.service")
        ++ (lib.optional (config.services.lidarr.enable or false) "lidarr-media-api-key.service");
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        User = cfg.user;
        Group = cfg.group;
        SupplementaryGroups =
          (lib.optional (config.services.radarr.enable or false) "radarr-api")
          ++ (lib.optional (config.services.sonarr.enable or false) "sonarr-api")
          ++ (lib.optional (config.services.lidarr.enable or false) "lidarr-api");
        UMask = "0077";
        ProtectSystem = "strict";
        ProtectHome = true;
        NoNewPrivileges = true;
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_UNIX"
        ];
        ExecStart = envFileScript;
      };
    };

    # Main Recyclarr service
    systemd.services.recyclarr = {
      description = "Sync TRaSH guides to arr application configuration";
      wantedBy = ["multi-user.target"];
      after = [
        "network.target"
        "recyclarr-setup.service"
      ];
      before = [
        "radarr.service"
        "sonarr.service"
        "lidarr.service"
      ];
      requires = ["recyclarr-setup.service"];
      serviceConfig = {
        Type = "oneshot";
        User = cfg.user;
        Group = cfg.group;
        StateDirectory = "recyclarr";
        Environment = [
          "RECYCLARR_CONFIG_DIR=${stateDir}"
          "RECYCLARR_DATA_DIR=${stateDir}"
        ];
        EnvironmentFile = "${stateDir}/env";
        ExecStart = "${lib.getExe cfg.package} sync --config ${effectiveConfigFile}";

        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        PrivateDevices = true;
        ProtectHostname = true;
        ProtectClock = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectKernelLogs = true;
        ProtectControlGroups = true;
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
        ];
        NoNewPrivileges = true;
        RestrictSUIDSGID = true;
        RemoveIPC = true;

        ReadWritePaths = [stateDir];
      };
    };

    # Timer for periodic sync
    systemd.timers.recyclarr = {
      description = "Timer for periodic Recyclarr configuration synchronization";
      wantedBy = ["timers.target"];
      partOf = ["recyclarr.service"];
      timerConfig = {
        OnCalendar = cfg.schedule;
        Persistent = true;
        RandomizedDelaySec = "5m";
        FixedRandomDelay = true;
      };
    };
  };
}
