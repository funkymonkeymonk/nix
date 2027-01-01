# Pi role - AI coding assistant with Pi
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.myConfig.roles.pi;
  host = config.myConfig.llmClient.serverHost;
  port = config.myConfig.llmClient.serverPort;
  bifrostBaseUrl =
    if config.myConfig.tailscale.enable
    then "http://megamanx:8081/v1"
    else "http://${host}:${port}/v1";
in {
  options.myConfig.roles.pi.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = "Pi coding agent with rtk";
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [
      (
        if config.myConfig.pi.package != null
        then config.myConfig.pi.package
        else pkgs.pi-coding-agent
      )
      pkgs.rtk
    ];

    # Enable pi configuration management via home-manager
    myConfig.pi.enable = true;
    myConfig.pi.npmPackages."pi-jev" = lib.mkDefault "^0.7.0";
    myConfig.pi.settings.defaultModel = lib.mkDefault config.myConfig.llmClient.defaultModel;

    # Default plugin selection. pluginsSource (the flake input providing these
    # plugins) is set at the composition point (archetype/host), not here, so
    # this role module does not need `inputs` directly. Override per-machine
    # with a direct assignment.
    myConfig.pi.plugins = lib.mkDefault ["pi-plugin-yaks"];

    # Use mkDefault so opencode wins if both are enabled
    myConfig.llmClient = {
      serverHost = lib.mkDefault "127.0.0.1";
      serverPort = lib.mkDefault "8080";
    };

    # Auto-configure bifrost as a model provider.
    # modelId must be a model alias served by the local oMLX stack.
    myConfig.pi.models.bifrost = lib.mkDefault {
      name = "Bifrost AI Gateway";
      provider = "bifrost";
      modelId = "";
      baseUrl = bifrostBaseUrl;
    };

    # Default global agent instructions — override per-machine with a direct assignment
    myConfig.pi.agentsMd = lib.mkDefault (builtins.readFile ../common/AGENTS.md);

    environment.variables = {
      PI_CODING_AGENT_DIR = "$HOME/.pi/agent";
    };

    environment.shellAliases = {
      llm-status = "curl http://${host}:${port}/status";
      pi-status = "ls -la ~/.pi/agent";
      pi-sessions = "ls -la ~/.pi/agent/sessions 2>/dev/null || echo 'No sessions yet'";
      pi-config = "cat ~/.pi/agent/settings.json 2>/dev/null || echo 'No settings file'";
    };
    # RTK integration is handled by modules/home-manager/pi-coding-agent.nix
  };
}
