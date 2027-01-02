# Prometheus node_exporter metrics exporter (NixOS).
#
# Declares the myConfig.nodeExporter options and wires the native NixOS
# services.prometheus.exporters.node service. This module is the single
# declaration site for the option and is imported by modules/nixos/base.nix,
# so every NixOS machine evaluates with node_exporter available (enabled by
# default); the Prometheus collector itself remains opt-in through
# modules/nixos/prometheus.nix.
#
# Each module that produces metrics registers its own textfile directory via
# myConfig.nodeExporter.textfileDirectories.
#
# The firewall is built here as a single aggregated assignment so that both
# the Prometheus collector port (when openFirewallTailscale is set) and the
# node_exporter port are wired into the same attrset, avoiding the two-module
# conflict where prometheus.nix and node-exporter.nix would otherwise both
# assign to networking.firewall.interfaces.
{
  config,
  lib,
  options,
  ...
}:
with lib; let
  nodeExporterCfg = config.myConfig.nodeExporter;

  # prometheus.nix is only imported by the type-server/headless-server
  # archetype, so the option may not exist. Guard on *presence*, matching the
  # pattern used for alertmanager wiring in prometheus.nix.
  hasPrometheus = builtins.hasAttr "prometheus" (options.myConfig or {});
  prometheusCfg =
    if hasPrometheus
    then config.myConfig.prometheus
    else {
      enable = false;
      port = 0;
      openFirewallTailscale = false;
    };
in {
  options.myConfig.nodeExporter = {
    enable = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Enable the node_exporter system metrics exporter.
      '';
    };

    port = mkOption {
      type = types.port;
      default = 9100;
      description = "Port for node_exporter HTTP server.";
    };

    enabledCollectors = mkOption {
      type = types.listOf types.str;
      default = [];
      description = "Additional node_exporter collectors to enable.";
    };

    textfileDirectories = mkOption {
      type = types.listOf types.str;
      default = [];
      description = ''
        Directories scanned by the node_exporter textfile collector. Each
        module that produces metrics (e.g. liquidctl-metrics,
        ultra-media-download-stage) registers its own directory here so
        producers never share or overwrite each other's files.
      '';
      example = ["/run/liquidctl-metrics" "/run/ultra-media-metrics"];
    };

    openFirewallInterfaces = mkOption {
      type = types.listOf types.str;
      default = ["tailscale0"];
      description = ''
        Network interfaces allowed to reach node_exporter. The default exposes
        metrics over Tailscale only; add a non-Tailscale interface explicitly
        when access from that network is intended. Set to [] for local-only
        access. The exporter listens on IPv4 interfaces, while this firewall
        list controls its network reachability.
      '';
    };
  };

  config = mkIf nodeExporterCfg.enable {
    services.prometheus.exporters.node = {
      enable = true;
      port = nodeExporterCfg.port;
      # The interface-specific firewall below restricts the wildcard socket
      # without relying on Tailscale's dynamic interface address.
      listenAddress = "0.0.0.0";
      enabledCollectors = nodeExporterCfg.enabledCollectors;
      extraFlags =
        map
        (dir: "--collector.textfile.directory=${dir}")
        nodeExporterCfg.textfileDirectories;
    };

    # Aggregate the Prometheus collector port (when openFirewallTailscale is set)
    # and the node_exporter port into one attrset assignment.
    networking.firewall.interfaces = let
      prometheusInterfaces =
        if prometheusCfg.enable && prometheusCfg.openFirewallTailscale
        then ["tailscale0"]
        else [];
      nodeExporterInterfaces = nodeExporterCfg.openFirewallInterfaces;
      allInterfaces = lib.unique (prometheusInterfaces ++ nodeExporterInterfaces);
    in
      genAttrs allInterfaces (iface: {
        allowedTCPPorts =
          (optional (builtins.elem iface prometheusInterfaces) prometheusCfg.port)
          ++ (optional (builtins.elem iface nodeExporterInterfaces) nodeExporterCfg.port);
      });
  };
}
