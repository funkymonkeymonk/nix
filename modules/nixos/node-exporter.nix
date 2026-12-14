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
{
  config,
  lib,
  ...
}:
with lib; let
  nodeExporterCfg = config.myConfig.nodeExporter;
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
      extraFlags =
        map
        (dir: "--collector.textfile.directory=${dir}")
        nodeExporterCfg.textfileDirectories;
    };

    networking.firewall.interfaces = genAttrs nodeExporterCfg.openFirewallInterfaces (_: {
      allowedTCPPorts = [nodeExporterCfg.port];
    });
  };
}
