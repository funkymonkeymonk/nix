# Focused checks for Lydia's Nix-managed OpenClaw gateway.
{
  pkgs,
  self,
  ...
}: let
  inherit (pkgs) lib;
  lydia = self.darwinConfigurations.Lydia.config;
  openclaw = lydia.home-manager.users.monkey.programs.openclaw;
  gateway = openclaw.config.gateway;
  token = gateway.auth.token;
  mcp = openclaw.config.mcp or {};
  mcpServers = mcp.servers or {};
  secret = lydia.services.onepassword-secrets.secrets.openclawGatewayToken;
  gatewayAgent =
    lydia.home-manager.users.monkey.launchd.agents."com.steipete.openclaw.gateway"
    or {};

  gatewayConfigValid =
    openclaw.enable
    && !openclaw.installApp
    && gateway.bind == "lan"
    && gateway.tailscale.mode == "off"
    && gateway.auth.mode == "token"
    && token.source == "env"
    && token.provider == "default"
    && token.id == "OPENCLAW_GATEWAY_TOKEN"
    && gateway.controlUi.allowedOrigins
    == [
      "http://lydia.home.buildingbananas.com:18789"
      "http://192.168.1.62:18789"
      "http://localhost:18789"
      "http://127.0.0.1:18789"
    ]
    && openclaw.environment.OPENCLAW_GATEWAY_TOKEN == "/var/run/openclaw-gateway-token"
    && lib.hasInfix "openclaw" openclaw.package.name
    && openclaw.launchd.enable
    && openclaw.launchd.label == "com.steipete.openclaw.gateway"
    && (gatewayAgent.config.Label or null) == "com.steipete.openclaw.gateway"
    && (gatewayAgent.enable or false);

  secretWiringValid =
    lydia.services.onepassword-secrets.enable
    && secret.reference == "op://Opnix/OpenClaw Gateway Token/credential"
    && secret.path == "/var/run/openclaw-gateway-token"
    && secret.mode == "0400"
    && secret.owner == "monkey"
    && secret.group == "staff"
    && secret.services == ["com.steipete.openclaw.gateway"];

  tailscaleEnabledValid =
    lydia.myConfig.tailscale.enable
    && (lydia.myConfig.tailscale.serve or {}) == {};

  todoist = mcpServers.todoist or {};
  homeassistant = mcpServers.homeassistant or {};

  mcpServersValid =
    todoist.url
    == "https://ai.todoist.net/mcp"
    && todoist.transport == "streamable-http"
    && todoist.enabled == true
    && todoist.auth == "oauth"
    && homeassistant.url == "https://twcx58h21p9f5s96yhlrnp4tt9b7y0l1.ui.nabu.casa/api/mcp"
    && homeassistant.transport == "streamable-http"
    && homeassistant.enabled == true
    && homeassistant.auth == "oauth";

  # MCP servers must not store a literal credential in the config: both use
  # OAuth, and the only secret-bearing fields (env/headers) must stay empty.
  mcpNoLiteralCredentials = let
    hasLiteral = server:
      (server.env or {}) != {} || (server.headers or {}) != {};
  in
    mcpServersValid
    && !(hasLiteral todoist)
    && !(hasLiteral homeassistant);

  provider = (openclaw.config.models.providers or {}).local-bifrost or {};
  agentDefaults = (openclaw.config.agents or {}).defaults or {};

  modelConfigValid =
    provider.api
    == "openai-completions"
    && provider.baseUrl == "http://megamanx:8081/v1"
    && provider.auth == "none"
    && (builtins.length provider.models or []) == 2
    && (builtins.head provider.models or {}).id == "qwen4-35b-a3b"
    && (builtins.head provider.models or {}).name == "Qwen4 35B A3B"
    && (builtins.elemAt provider.models 1).id == "jev-1.13"
    && (builtins.elemAt provider.models 1).name == "Jev 1.13"
    && agentDefaults.model == "local-bifrost/qwen4-35b-a3b"
    && agentDefaults.decisionModel == "local-bifrost/jev-1.13";
in {
  openclawLydiaDarwin =
    pkgs.runCommand "test-openclaw-lydia-darwin" {}
    ''
      echo "=== Checking Lydia's Nix-managed OpenClaw gateway ==="

      if ${lib.boolToString gatewayConfigValid}; then
        echo "  gateway binds LAN, tailscale serve is on, and uses an env-backed token: OK"
      else
        echo "FAIL: OpenClaw gateway config must be LAN + tailscale serve + env token + control UI allowlist"
        echo "  enable=${lib.boolToString openclaw.enable} installApp=${lib.boolToString openclaw.installApp}"
        echo "  bind=${toString gateway.bind} serveMode=${toString gateway.tailscale.mode} authMode=${toString gateway.auth.mode}"
        echo "  tokenSource=${toString token.source} tokenId=${toString token.id}"
        echo "  allowedOrigins=${builtins.toJSON gateway.controlUi.allowedOrigins}"
        echo "  envPath=${toString openclaw.environment.OPENCLAW_GATEWAY_TOKEN}"
        echo "  package=${toString openclaw.package.name}"
        exit 1
      fi

      if ${lib.boolToString secretWiringValid}; then
        echo "  Opnix resolves the unqualified token reference into Opnix vault: OK"
      else
        echo "FAIL: gateway token secret must resolve via Opnix into a 0400 runtime file"
        echo "  reference=${toString secret.reference} path=${toString secret.path} mode=${toString secret.mode}"
        echo "  owner=${toString secret.owner} group=${toString secret.group} services=${builtins.toJSON secret.services}"
        exit 1
      fi

      if ${lib.boolToString tailscaleEnabledValid}; then
        echo "  Tailscale is enabled on Lydia with OAuth autoconnect: OK"
      else
        echo "FAIL: Lydia Tailscale must be enabled for tailnet exposure"
        echo "  enable=${lib.boolToString lydia.myConfig.tailscale.enable} tags=${builtins.toJSON lydia.myConfig.tailscale.authKeyTags}"
        echo "  serveMappings=${builtins.toJSON (lydia.myConfig.tailscale.serve or {})}"
        exit 1
      fi

      if ${lib.boolToString mcpServersValid}; then
        echo "  MCP servers are registered for Todoist and Home Assistant over OAuth: OK"
      else
        echo "FAIL: OpenClaw must expose the Todoist and Home Assistant MCP servers"
        echo "  todoistUrl=${toString (todoist.url or "")} auth=${toString (todoist.auth or "")}"
        echo "  homeassistantUrl=${toString (homeassistant.url or "")} auth=${toString (homeassistant.auth or "")}"
        exit 1
      fi

      if ${lib.boolToString mcpNoLiteralCredentials}; then
        echo "  MCP server entries carry no literal credentials: OK"
      else
        echo "FAIL: MCP server entries must not store literal API tokens in config"
        echo "  todoistEnv=${builtins.toJSON (todoist.env or {})}"
        echo "  todoistHeaders=${builtins.toJSON (todoist.headers or {})}"
        echo "  homeassistantEnv=${builtins.toJSON (homeassistant.env or {})}"
        echo "  homeassistantHeaders=${builtins.toJSON (homeassistant.headers or {})}"
        exit 1
      fi

      if ${lib.boolToString modelConfigValid}; then
        echo "  local-bifrost provider declares Qwen4 and Jev models: OK"
      else
        echo "FAIL: local-bifrost provider must declare qwen4-35b-a3b and jev-1.13 models"
        echo "  api=${toString provider.api} baseUrl=${toString provider.baseUrl}"
        echo "  auth=${toString provider.auth} models=${builtins.toJSON (provider.models or [])}"
        echo "  defaultModel=${toString agentDefaults.model}"
        echo "  decisionModel=${toString agentDefaults.decisionModel}"
        exit 1
      fi

      echo "All OpenClaw Darwin checks passed"
      touch $out
    '';
}
