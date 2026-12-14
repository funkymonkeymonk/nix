# Liquidctl AIO cooler metrics exporter
#
# Samples liquidctl status and publishes liquid temperature, flow rate, and
# fan/pump RPM data to the node_exporter textfile collector.
#
# The module creates a systemd service and timer that periodically runs
# `liquidctl status --json`, parses the output, and writes Prometheus
# metrics to the configured textfile directory.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.myConfig.liquidctlMetrics;
  scriptPath = ./scripts/liquidctl-metrics.sh;

  # Systemd service to run the metrics collector
  service = {
    description = "Collect liquidctl AIO cooler metrics for Prometheus";
    wantedBy = ["multi-user.target"];
    wants = ["network-online.target"];
    after = ["network-online.target"];

    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${scriptPath}";
      User = "root"; # liquidctl needs USB access
      Group = "root";

      # Security hardening
      ProtectSystem = "strict";
      ProtectHome = true;
      ReadWritePaths = [cfg.directory];

      # Timeout to prevent hanging
      TimeoutStartSec = "10s";
    };
  };

  # Timer to run the metric collection periodically
  timer = {
    wantedBy = ["timers.target"];
    timerConfig = {
      OnBootSec = "30s";
      OnUnitActiveSec = "${toString cfg.interval}s";
      Unit = "liquidctl-metrics.service";
    };
  };
in {
  options.myConfig.liquidctlMetrics = {
    enable = lib.mkEnableOption "liquidctl AIO cooler metrics exporter";

    directory = lib.mkOption {
      type = lib.types.str;
      default = "/run/liquidctl-metrics";
      description = "Directory where liquidctl metrics .prom files are written for node_exporter textfile collector.";
      example = "/var/lib/liquidctl-metrics";
    };

    interval = lib.mkOption {
      type = lib.types.ints.positive;
      default = 30;
      description = "Interval in seconds between liquidctl metrics collections.";
      example = 60;
    };
  };

  config = lib.mkIf cfg.enable {
    # Ensure the metrics directory exists with proper permissions
    systemd.tmpfiles.rules = [
      "d ${cfg.directory} 0755 root root - -"
    ];

    # Add liquidctl to system packages so the command is available
    environment.systemPackages = [pkgs.liquidctl];

    # Create the metrics collection service
    systemd.services.liquidctl-metrics = service;

    # Create the timer to run it periodically
    systemd.timers.liquidctl-metrics = timer;

    # Register this producer's directory with node_exporter's textfile collector.
    # Append (rather than overwrite) so other producers keep their own
    # directories; each module owns a distinct directory.
    myConfig.nodeExporter.textfileDirectories = lib.lists.unique ([cfg.directory] ++ config.myConfig.nodeExporter.textfileDirectories);
  };
}
