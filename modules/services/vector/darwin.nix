# Vector log shipper for Darwin (macOS)
# Tails this repo's launchd service log convention (/tmp/<service>.log and
# /tmp/<service>.error.log, set by every darwin.nix service module's
# StandardOutPath/StandardErrorPath) and ships them to Loki.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.myConfig.vector;

  commonLib = import ../../common/lib.nix {inherit lib;};

  primaryUser = commonLib.primaryUser config;
  darwinHomeDir = commonLib.darwinHomeDir config;
  dataDir = cfg.dataDir;

  lokiEndpoint = "http://${config.myConfig.collector.destinationHostname}:${toString cfg.lokiPort}";

  vectorConfig = {
    data_dir = dataDir;

    sources.service_logs = {
      type = "file";
      include = cfg.logGlobs;
      read_from = "beginning";
    };

    sinks.loki = {
      type = "loki";
      inputs = ["service_logs"];
      endpoint = lokiEndpoint;
      encoding.codec = "text";
      # Loki rejects large, uncompressed pushes under sustained load. Gzip and
      # smaller batches keep each request within the collector's ingest budget;
      # a request rate cap and bounded retries stop the sink from retrying a
      # single lost batch indefinitely while the file source keeps reading.
      compression = "gzip";
      batch = {
        max_bytes = 262144;
        timeout_secs = 5;
      };
      request = {
        rate_limit_num = 5;
        rate_limit_duration_secs = 1;
        timeout_secs = 60;
        retry_attempts = 10;
      };
      labels = {
        job = "vector";
        host = cfg.hostLabel;
        filename = "{{ file }}";
      };
    };
  };

  configFile = pkgs.writeText "vector.yaml" (builtins.toJSON vectorConfig);

  vectorScript = pkgs.writeShellScript "vector-launchd-service" ''
    set -euo pipefail

    mkdir -p "${dataDir}"

    exec ${pkgs.vector}/bin/vector \
      --config ${configFile}
  '';
in {
  options.myConfig.vector = {
    generatedConfig = lib.mkOption {
      type = lib.types.path;
      default = configFile;
      readOnly = true;
      internal = true;
      description = "Generated Vector configuration file path";
    };

    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Enable Vector log shipper (tails local service logs, ships to Loki)";
    };

    logGlobs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = ["/tmp/*.log"];
      description = "Glob patterns for log files to tail. Matches this repo's launchd StandardOutPath/StandardErrorPath convention (/tmp/<service>.log, /tmp/<service>.error.log).";
    };

    lokiPort = lib.mkOption {
      type = lib.types.port;
      default = 3100;
      description = "HTTP port used for the configured collector destination hostname.";
    };

    hostLabel = lib.mkOption {
      type = lib.types.str;
      default = config.networking.hostName;
      description = "Value for the 'host' label attached to all shipped log lines";
    };

    dataDir = lib.mkOption {
      type = lib.types.str;
      default = "${darwinHomeDir}/Library/Application Support/Vector";
      description = "Directory for Vector's file-tailing checkpoint state";
    };
  };

  config = lib.mkIf cfg.enable {
    launchd.daemons.vector = {
      command = vectorScript;
      serviceConfig = {
        Label = "com.datadoghq.vector";
        RunAtLoad = true;
        KeepAlive = true;
        UserName = primaryUser;
        StandardOutPath = "/tmp/vector.log";
        StandardErrorPath = "/tmp/vector.error.log";
        WorkingDirectory = darwinHomeDir;
        EnvironmentVariables = {
          HOME = darwinHomeDir;
          USER = primaryUser;
        };
      };
    };

    system.activationScripts.postActivation.text = lib.mkAfter ''
      mkdir -p "${dataDir}"
    '';

    myConfig.serviceRegistry = commonLib.mkServiceRegistry "vector" {
      displayName = "Vector";
      port = 0;
      label = "com.datadoghq.vector";
      errorLog = "/tmp/vector.error.log";
      enabled = cfg.enable;
    };
  };
}
