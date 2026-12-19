{
  pkgs,
  self,
  inputs,
  ...
}: let
  catalog = import ../library/machines/catalog.nix {inherit inputs;};
  inferenceArchetypeSource = builtins.readFile ../library/archetypes/headless-inference-darwin.nix;
  hasConfig = name: builtins.hasAttr name self.darwinConfigurations;
  hasCatalogModule = suffix: machine:
    pkgs.lib.any
    (module:
      (builtins.isPath module || builtins.isString module)
      && pkgs.lib.hasSuffix suffix (builtins.toString module))
    machine.modules;

  darwinMachinesTest = pkgs.runCommand "test-darwin-machines" {} ''
    echo "=== Testing Darwin Machine Configurations ==="
    echo ""

    # Lydia replaces the obsolete darwin-server identity.
    ${
      if !(hasConfig "darwin-server") && hasConfig "Lydia" && !(catalog ? darwin-server) && catalog ? Lydia
      then ""
      else ''echo "FAIL: obsolete darwin-server must be replaced by Lydia"; exit 1''
    }
    echo "  Lydia replaces darwin-server ✓"

    ${
      if
        hasCatalogModule "/machines/Lydia" catalog.Lydia
        && !hasCatalogModule "/archetypes/vm-management-darwin.nix" catalog.Lydia
        && hasCatalogModule "/archetypes/headless-inference-darwin.nix" catalog.MegamanX
        && !hasCatalogModule "/hosts/megamanx" catalog.MegamanX
        && !hasCatalogModule "/machines/megamanx" catalog.MegamanX
        && pkgs.lib.hasInfix "./base-darwin.nix" inferenceArchetypeSource
        && !builtins.pathExists ../hosts/megamanx
        && !builtins.pathExists ../machines/megamanx
      then ""
      else ''echo "FAIL: Darwin servers must be composed from catalog archetypes without host directories"; exit 1''
    }
    echo "  Lydia uses its workstation machine module ✓"

    ${
      if hasConfig "wweaver" && hasConfig "MegamanX"
      then ""
      else ''echo "FAIL: Darwin machine configurations should be exposed by flake-parts modules"; exit 1''
    }
    echo "  Darwin machine targets: defined ✓"

    # The generic type target was redundant with the shared server archetype.
    ${
      if !hasConfig "type-darwin-server"
      then ""
      else ''echo "FAIL: redundant type-darwin-server should be removed"; exit 1''
    }
    echo "  type-darwin-server: removed ✓"

    # Lydia is a workstation and must retain remote access after activation.
    ${
      let
        lydia = self.darwinConfigurations.Lydia.config;
      in
        if
          lydia.myConfig.ssh.enable
          && lydia.services.openssh.enable
          && lydia.system.configurationRevision == (self.rev or self.dirtyRev or null)
          && lydia.launchd.daemons.nix-auto-upgrade.serviceConfig.ProgramArguments
          == [
            "${inputs.nix-darwin.packages.aarch64-darwin.darwin-rebuild}/bin/darwin-rebuild"
            "switch"
            "--flake"
            "github:funkymonkeymonk/nix#Lydia"
          ]
          && lydia.launchd.daemons.nix-auto-upgrade.serviceConfig.StartCalendarInterval.Hour == 2
          && lydia.launchd.daemons.nix-auto-upgrade.serviceConfig.StartCalendarInterval.Minute == 0
          && lydia.launchd.daemons.nix-auto-upgrade.serviceConfig.StandardOutPath == "/var/log/nix-auto-upgrade.log"
          && lydia.launchd.daemons.nix-auto-upgrade.serviceConfig.StandardErrorPath == "/var/log/nix-auto-upgrade.log"
          && lydia.myConfig.roles.developer.enable
          && lydia.myConfig.roles.desktop.enable
          && lydia.myConfig.roles.workstation.enable
          && lydia.myConfig.roles.pi.enable
          && !(lydia.myConfig.lume.enable or false)
          && !(lydia.launchd.daemons ? lume)
          && !(lydia.myConfig.prometheus.enable or false)
          && !(lydia.myConfig.loki.enable or false)
          && !(lydia.myConfig.alertmanager.enable or false)
          && lydia.system.stateVersion == 4
          && lydia.system.primaryUser == "monkey"
          && lydia.determinateNix.enable
          && lydia.determinateNix.determinateNixd.garbageCollector.strategy == "automatic"
          && !lydia.nix.enable
          && lydia.system.configurationRevision == (self.rev or self.dirtyRev or null)
        then ""
        else ''echo "FAIL: Lydia must use the workstation profile and keep SSH available"; exit 1''
    }
    echo "  Lydia workstation profile and SSH access: ✓"

    # Pi clients fall back to their local Bifrost endpoints without Tailscale.
    ${
      let
        megamanx = self.darwinConfigurations.MegamanX.config;
        zero = self.nixosConfigurations.zero.config;
        lydia = self.darwinConfigurations.Lydia.config;
        wweaver = self.darwinConfigurations.wweaver.config;
        discoveryExtension = ".pi/agent/extensions/bifrost-discovery/index.ts";
        metadataExtension = ".pi/agent/extensions/bifrost-discovery/model-metadata.mjs";
      in
        if
          megamanx.myConfig.pi.models.bifrost.baseUrl
          == "http://127.0.0.1:8081/v1"
          && zero.myConfig.pi.models.bifrost.baseUrl == "http://127.0.0.1:8080/v1"
          && zero.myConfig.pi.models ? opencode-go
          && zero.myConfig.pi.settings.defaultProvider == "opencode-go"
          && megamanx.myConfig.pi.settings.defaultProvider == "opencode-go"
          && builtins.hasAttr discoveryExtension megamanx.home-manager.users.monkey.home.file
          && builtins.hasAttr metadataExtension megamanx.home-manager.users.monkey.home.file
          && pkgs.lib.hasInfix "http://127.0.0.1:8081/v1" megamanx.home-manager.users.monkey.home.file.${discoveryExtension}.text
          && pkgs.lib.hasInfix "model-metadata.mjs" megamanx.home-manager.users.monkey.home.file.${discoveryExtension}.text
          && !lydia.myConfig.tailscale.enable
          && !(wweaver.myConfig.tailscale.enable or false)
          && lydia.myConfig.pi.models.bifrost.baseUrl == "http://127.0.0.1:8080/v1"
          && !(pkgs.lib.hasInfix "megamanx" wweaver.myConfig.pi.models.bifrost.baseUrl)
        then ""
        else ''echo "FAIL: Pi Bifrost should follow tailnet membership while preserving providers and discovery"; exit 1''
    }
    echo "  Pi Bifrost endpoint follows tailnet membership and preserves defaults ✓"

    ${
      let
        megamanx = self.darwinConfigurations.MegamanX.config;
      in
        if
          !megamanx.myConfig.roles.developer.enable
          && !megamanx.myConfig.roles.desktop.enable
          && !megamanx.myConfig.roles.workstation.enable
          && !megamanx.myConfig.roles.entertainment.enable
          && !megamanx.myConfig.roles.homebrew.enable
          && !megamanx.myConfig.roles.developer.enable
          && !megamanx.myConfig.roles.opencode.enable
          && megamanx.myConfig.roles.pi.enable
          && megamanx.myConfig.pi.opencodeGoOnePasswordItem == "OpenCode Service Account - MegamanX/credential"
          && megamanx.myConfig.pi.jevOnePasswordItem == "OpenCode Service Account - MegamanX/credential"
          && megamanx.myConfig.pi.npmPackages."pi-jev" == "^0.7.0"
          && megamanx.myConfig.pi.settings.defaultProvider == "opencode-go"
          && megamanx.myConfig.pi.settings.defaultModel == "gpt-6-luna"
          && megamanx.home-manager.users.monkey.home.sessionVariables.PI_JEV_BASE_URL == "https://opencode.ai/inference/systemone"
          && megamanx.home-manager.users.monkey.home.sessionVariables.TYPESAFE_DEFAULT_MODEL == "jev-1.13"
          && megamanx.home-manager.users.monkey.programs.onepassword-secrets.secrets.pijevApiKey.reference == "op://Opnix/OpenCode Service Account - MegamanX/credential"
          && megamanx.home-manager.users.monkey.programs.onepassword-secrets.secrets.pijevApiKey.path == ".pi/agent/secrets/typesafe_api_key"
          && !megamanx.home-manager.users.monkey.programs.onepassword-secrets.enable
          && megamanx.services.onepassword-secrets.secrets.monkeyPijevApiKey.path == "/Users/monkey/.pi/agent/secrets/typesafe_api_key"
          && megamanx.services.onepassword-secrets.secrets.monkeyPijevApiKey.owner == "monkey"
          && megamanx.services.onepassword-secrets.secrets.monkeyPijevApiKey.mode == "0600"
          && megamanx.services.onepassword-secrets.secrets.monkeyPiopencodeGoApiKey.path == "/Users/monkey/.pi/agent/secrets/opencode-go-apikey"
          && megamanx.home-manager.users.monkey.home.file.".pi/agent/auth.json".text
          == builtins.toJSON {
            "opencode-go" = {
              type = "api_key";
              key = "!cat ~/.pi/agent/secrets/opencode-go-apikey";
            };
          }
          && !(megamanx.home-manager.users.monkey.home.activation ? piOpenCodeGoAuth)
          && megamanx.services.onepassword-secrets.enable
          && megamanx.myConfig.pi.pluginsSource != null
          && megamanx.myConfig.zellij.enable
          && megamanx.myConfig.llmClient.serverPort == "8081"
          && megamanx.myConfig.omlx.enable
          && megamanx.myConfig.omlx.server.host == "127.0.0.1"
          && megamanx.myConfig.omlx.maxConcurrentRequests == 4
          && megamanx.myConfig.omlx.hotCacheMaxSize == "20GB"
          && megamanx.launchd.daemons ? omlx
          && !(megamanx.launchd.user.agents ? omlx)
          && !(megamanx.services.tailscale.enable or false)
          && !(megamanx.launchd.daemons ? tailscaled)
          && !(megamanx.myConfig.nodeExporter.listenOnTailscale or false)
          && (megamanx.myConfig.vector.enable or false)
          && megamanx.myConfig.collector.destinationHostname == "drlight"
          && (megamanx.myConfig.vector.hostLabel or "") == "MegamanX"
          && builtins.elem "/Users/monkey/Library/Logs/omlx/*.log" (megamanx.myConfig.vector.logGlobs or [])
          && megamanx.myConfig.bifrost.enable
          && megamanx.myConfig.bifrost.host == "0.0.0.0"
          && megamanx.myConfig.bifrost.logLevel == "info"
          && megamanx.myConfig.bifrost.upstreams."opencode-go".type == "opencode-go"
          && megamanx.myConfig.bifrost.upstreams."opencode-go".apiKeyFile == ".pi/agent/secrets/opencode-go-apikey"
          && builtins.length megamanx.myConfig.bifrost.upstreams.omlx.models == 17
          && builtins.elem "mlx-community--GLM-4.7-Flash-4bit" megamanx.myConfig.bifrost.upstreams.omlx.models
          && builtins.elem "qwen4-35b-a3b" megamanx.myConfig.bifrost.upstreams.omlx.models
          && !(builtins.elem "mlx-community--Qwen3-Embedding-4B-4bit-DWQ" megamanx.myConfig.bifrost.upstreams.omlx.models)
          && builtins.elem "omlx" megamanx.myConfig.bifrost.auth.additionalVirtualKeys.zero.providers
          && builtins.elem "opencode-go" megamanx.myConfig.bifrost.auth.additionalVirtualKeys.zero.providers
          && megamanx.myConfig.bifrost.modelMetadata."omlx/qwen4-35b-a3b".contextLength == 128000
          && megamanx.myConfig.bifrost.modelMetadata."omlx/qwen4-35b-a3b".maxOutputTokens == 30720
          && (megamanx.myConfig.tailscale.serve or {}) == {}
          && !(builtins.hasAttr "tailscale-serve-bifrost" megamanx.launchd.daemons)
          && !(megamanx.myConfig.prometheus.enable or false)
          && !(megamanx.launchd.daemons ? prometheus)
          && megamanx.myConfig.nodeExporter.enable
          && megamanx.myConfig.searxng.enable
          && !(megamanx.myConfig.lume.enable or false)
          && megamanx.system.stateVersion == 4
          && megamanx.system.primaryUser == "monkey"
          && !(megamanx.myConfig.temporal.enable or false)
          && !(megamanx.launchd.daemons ? temporal)
          && !(builtins.elem pkgs.temporal-cli megamanx.environment.systemPackages)
          && pkgs.lib.hasInfix "ghostty-terminfo" megamanx.environment.variables.TERMINFO_DIRS
        then ""
        else ''echo "FAIL: MegamanX should be a minimal remotely accessible headless server"; exit 1''
    }
    echo "  MegamanX: headless inference server without Temporal ✓"

    ${
      let
        opnixService = self.darwinConfigurations.MegamanX.config.launchd.daemons.opnix-secrets.serviceConfig;
      in
        if
          (opnixService.RunAtLoad or false)
          && (opnixService.KeepAlive or null) == false
        then ""
        else ''echo "FAIL: MegamanX Opnix must not restart after a failed secret resolution"; exit 1''
    }
    echo "  MegamanX Opnix runs at load without failure restarts ✓"

    ${
      let
        megamanx = self.darwinConfigurations.MegamanX.config;
        opnixConfig = megamanx.services.onepassword-secrets;
      in
        if
          opnixConfig.outputDir
          == "/usr/local/var/opnix/secrets"
          && opnixConfig.outputDir != "/"
          && opnixConfig.secrets.monkeyPijevApiKey.path == "/Users/monkey/.pi/agent/secrets/typesafe_api_key"
          && opnixConfig.secrets.monkeyPiopencodeGoApiKey.path == "/Users/monkey/.pi/agent/secrets/opencode-go-apikey"
          && opnixConfig.secrets.bifrostZeroApiKey.path == "/var/run/bifrost-zero-api-key"
        then ""
        else ''echo "FAIL: MegamanX Opnix must use a dedicated output directory and preserve absolute secret paths"; exit 1''
    }
    echo "  MegamanX Opnix avoids chmod on filesystem root ✓"

    ${
      let
        megamanx = self.darwinConfigurations.MegamanX.config;
        sshConfig = megamanx.environment.etc."ssh/sshd_config.d/100-nix-darwin.conf".text;
      in
        if
          megamanx.services.openssh.enable
          && pkgs.lib.hasInfix "trusted-users = root monkey nixbuilder" megamanx.environment.etc."nix/nix.custom.conf".text
          && megamanx.users.users.nixbuilder.isHidden
          && megamanx.users.users.nixbuilder.openssh.authorizedKeys.keys != []
          && megamanx.myConfig.onepassword.defaultVault == "Opnix"
          && megamanx.myConfig.onepassword.sudoPasswordRef == "MegamanX Sudo Password/password"
          && !pkgs.lib.hasInfix "NOPASSWD" megamanx.security.sudo.extraConfig
          && pkgs.lib.hasInfix "PasswordAuthentication yes" sshConfig
          && pkgs.lib.hasInfix "Match User nixbuilder" sshConfig
          && pkgs.lib.hasInfix "AuthenticationMethods publickey" sshConfig
          && pkgs.lib.hasInfix "PasswordAuthentication no" sshConfig
          && pkgs.lib.hasInfix "KbdInteractiveAuthentication no" sshConfig
          && pkgs.lib.hasInfix "Match all" sshConfig
          && builtins.hasAttr "caddy" megamanx.myConfig
          && megamanx.myConfig.caddy.enable
          && builtins.hasAttr "resolver/internal" megamanx.environment.etc
          && megamanx.environment.etc."resolver/internal".text == "nameserver 127.0.0.1\nport 5354\n"
          && builtins.hasAttr "dnsmasq" megamanx.launchd.user.agents
          && builtins.hasAttr "caddy" megamanx.launchd.user.agents
        then ""
        else ''echo "FAIL: MegamanX deployment must keep .internal DNS and password SSH available"; exit 1''
    }
    echo "  MegamanX: .internal resolver and password SSH remain enabled ✓"

    ${
      let
        lydia = self.darwinConfigurations.Lydia.config;
        wweaver = self.darwinConfigurations.wweaver.config;
      in
        if
          builtins.hasAttr "ssh" lydia.myConfig
          && lydia.myConfig.ssh.enable
          && lydia.services.openssh.enable
          && lydia.users.users.monkey.openssh.authorizedKeys.keys != []
          && !(lydia.users.users ? nixbuilder)
          && !(pkgs.lib.hasInfix "nixbuilder" (lydia.environment.etc."nix/nix.custom.conf".text or ""))
          && lydia.myConfig.roles.developer.enable
          && lydia.myConfig.roles.desktop.enable
          && lydia.myConfig.roles.workstation.enable
          && lydia.system.stateVersion == 4
          && lydia.system.primaryUser == "monkey"
          && !(lydia.myConfig.lume.enable or false)
          && !(lydia.launchd.daemons ? lume)
          && !(lydia.myConfig.omlx.enable or false)
          && !(lydia.myConfig.bifrost.enable or false)
          && !(lydia.myConfig.searxng.enable or false)
          && !(lydia.myConfig.caddy.enable or false)
          && builtins.hasAttr "ssh" wweaver.myConfig
          && !wweaver.myConfig.ssh.enable
          && !wweaver.services.openssh.enable
        then ""
        else ''echo "FAIL: Darwin SSH must default off and only be enabled by explicit host opt-in"; exit 1''
    }
    echo "  Darwin SSH: Lydia and MegamanX opt in; wweaver remains disabled ✓"

    ${
      let
        lydia = self.darwinConfigurations.Lydia.config;
        openclaw = lydia.home-manager.users.monkey.programs.openclaw;
        secret = lydia.services.onepassword-secrets.secrets.openclawGatewayToken;
      in
        if
          lydia.myConfig.tailscale.enable
          && (lydia.myConfig.tailscale.serve or {}) == {}
          && openclaw.enable
          && !openclaw.installApp
          && openclaw.config.gateway.bind == "loopback"
          && openclaw.config.gateway.tailscale.mode == "serve"
          && openclaw.config.gateway.auth.mode == "token"
          && openclaw.config.gateway.auth.token.source == "env"
          && openclaw.config.gateway.auth.token.id == "OPENCLAW_GATEWAY_TOKEN"
          && openclaw.config.gateway.controlUi.allowedOrigins
          == [
            "https://lydia.home.buildingbananas.com:18789"
            "https://localhost:18789"
            "https://127.0.0.1:18789"
          ]
          && openclaw.environment.OPENCLAW_GATEWAY_TOKEN == "/var/run/openclaw-gateway-token"
          && lydia.services.onepassword-secrets.enable
          && secret.reference == "op://Opnix/OpenClaw Gateway Token/credential"
          && secret.path == "/var/run/openclaw-gateway-token"
          && secret.mode == "0400"
          && secret.owner == "monkey"
          && secret.group == "staff"
          && secret.services == ["com.steipete.openclaw.gateway"]
        then ""
        else ''echo "FAIL: Lydia must expose the OpenClaw gateway over the tailnet with Tailscale Serve"; exit 1''
    }
    echo "  Lydia OpenClaw gateway and tailnet-only exposure: ✓"

    ${
      let
        wweaver = self.darwinConfigurations.wweaver.config;
      in
        if
          wweaver.myConfig.roles.pi.enable
          && !(wweaver.myConfig.pi.npmPackages ? "pi-jev")
          && wweaver.myConfig.pi.npmPackages."pi-subagents" == "^0.51.0"
          && wweaver.myConfig.onepassword.defaultVault == "Opnix"
          && wweaver.myConfig.onepassword.sudoPasswordRef == "op://Employee/wweaver Sudo Password/password"
          && wweaver.myConfig.pi.jevOnePasswordItem == ""
          && !(wweaver.home-manager.users.wweaver.home.sessionVariables ? PI_JEV_BASE_URL)
          && !(wweaver.home-manager.users.wweaver.home.sessionVariables ? TYPESAFE_DEFAULT_MODEL)
          && !(wweaver.home-manager.users.wweaver.programs.onepassword-secrets.secrets ? pijevApiKey)
        then ""
        else ''echo "FAIL: wweaver should disable Jev and omit its 1Password key"; exit 1''
    }
    echo "  wweaver: Jev disabled; no Jev 1Password secret configured ✓"

    echo ""
    echo "All Darwin machine tests passed"
    touch $out
  '';
in {
  inherit darwinMachinesTest;
}
