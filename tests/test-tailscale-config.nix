# Catalog and resolved-configuration checks for the shared Tailscale enrollment policy.
{
  pkgs,
  self,
  inputs,
  ...
}: let
  inherit (pkgs) lib;
  stubs = import ./stubs.nix {inherit pkgs;};
  catalog = import ../library/machines/catalog.nix {inherit inputs;};

  machine = name: entry: systemConfig: expectedTags: {
    inherit name expectedTags;
    catalogPolicy = entry.overrides.tailscale or {};
    configuredPolicy = systemConfig.myConfig.tailscale;
    staticKeyConfigured = systemConfig.myConfig.onepassword.secrets ? tailscaleAuthKey;
  };

  enabledMachines = [
    (machine "drlight" catalog.drlight self.nixosConfigurations.drlight.config ["tag:home-lab" "tag:media-center"])
  ];

  gatewayMachines = [
    {
      name = "type-nas";
      config = self.nixosConfigurations.type-nas.config;
    }
    {
      name = "type-server";
      config = self.nixosConfigurations.type-server.config;
    }
    {
      name = "type-server-arm";
      config = self.nixosConfigurations.type-server-arm.config;
    }
    {
      name = "type-desktop";
      config = self.nixosConfigurations.type-desktop.config;
    }
    {
      name = "zero";
      config = self.nixosConfigurations.zero.config;
    }
    {
      name = "drlight";
      config = self.nixosConfigurations.drlight.config;
    }
    {
      name = "wweaver";
      config = self.darwinConfigurations.wweaver.config;
    }
    {
      name = "MegamanX";
      config = self.darwinConfigurations.MegamanX.config;
    }
    {
      name = "Lydia";
      config = self.darwinConfigurations.Lydia.config;
    }
  ];

  drlightGateway = self.nixosConfigurations.drlight.config;
  drlightLanFirewall = drlightGateway.networking.firewall.interfaces.eno1 or {};
  drlightTailnetFirewall = drlightGateway.networking.firewall.interfaces.tailscale0 or {};
  drlightDnsmasq = drlightGateway.services.dnsmasq.settings or {};
  # Lydia and Drlight are the only machines with Tailscale enabled. Lydia uses
  # OpenClaw's native Tailscale Serve on the tailnet hostname; Drlight serves
  # Bifrost through the repo's launchd Serve mapping.
  tailscaleEnabledMachine = name: name == "drlight" || name == "Lydia";
  gatewayCatalogValid =
    lib.all
    (
      machine:
        if tailscaleEnabledMachine machine.name
        then machine.config.myConfig.tailscale.enable
        else !(machine.config.myConfig.tailscale.enable or false)
    )
    gatewayMachines;
  # Only Drlight uses a repo-level Serve mapping. Lydia exposes OpenClaw via
  # OpenClaw's native Tailscale Serve, so its repo serve mapping stays empty.
  nonDrlightServeDisabled =
    lib.all
    (
      machine:
        machine.name
        == "drlight"
        || (machine.config.myConfig.tailscale.serve or {}) == {}
    )
    gatewayMachines;
  drlightTailnetTcpPorts = drlightTailnetFirewall.allowedTCPPorts or [];
  drlightTailnetUdpPorts = drlightTailnetFirewall.allowedUDPPorts or [];
  drlightLanMirrorsTailnetTcp = lib.all (port: builtins.elem port (drlightLanFirewall.allowedTCPPorts or [])) drlightTailnetTcpPorts;
  drlightLanMirrorsTailnetUdp = lib.all (port: builtins.elem port (drlightLanFirewall.allowedUDPPorts or [])) drlightTailnetUdpPorts;
  drlightLanPortsNotGlobal =
    lib.all
    (port: !(builtins.elem port (drlightGateway.networking.firewall.allowedTCPPorts or [])))
    (drlightLanFirewall.allowedTCPPorts or []);
  drlightNodeExporterLanEnabled =
    builtins.elem "eno1" (drlightGateway.myConfig.nodeExporter.openFirewallInterfaces or []);

  machinePolicyValid = item:
    (item.catalogPolicy.enable or false)
    == true
    && item.configuredPolicy.enable == true
    && (item.catalogPolicy.authKeyTags or []) == item.expectedTags
    && item.configuredPolicy.authKeyTags == item.expectedTags
    && !(item.catalogPolicy ? authKeyMode)
    && !(item.catalogPolicy ? authKeyOpnixItem)
    && !(item.configuredPolicy ? authKeyMode)
    && !(item.configuredPolicy ? authKeyOpnixItem)
    && !item.staticKeyConfigured;

  armServer = catalog.type-server-arm;
  armServerConfig = self.nixosConfigurations.type-server-arm.config;
  armServerDisabled =
    (armServer.overrides.tailscale.enable or null)
    == false
    && armServerConfig.myConfig.tailscale.enable == false;

  zeroAuthDaemon = drlightGateway.systemd.services."tailscale-autoconnect" or {};
  zeroAuthScript = zeroAuthDaemon.script or "";
  mockSleep = pkgs.writeShellScriptBin "sleep" ''exit 0'';
  unknownStatusScript =
    builtins.replaceStrings
    [(lib.escapeShellArg "/run/devenv/tailscale-auth-key")]
    ["\"$TMPDIR/auth-key\""]
    zeroAuthScript;
  zeroAuthAdapterValid =
    drlightGateway.services.tailscale.enable
    && (zeroAuthDaemon.serviceConfig.Type or null) == "oneshot"
    && lib.hasInfix "/run/devenv/tailscale-auth-key" zeroAuthScript
    && lib.hasInfix "tailscale status --json" zeroAuthScript
    && lib.hasInfix "BackendState" zeroAuthScript
    && lib.hasInfix "Running" zeroAuthScript
    && lib.hasInfix "tailscale up" zeroAuthScript
    && lib.hasInfix "rm -f" zeroAuthScript;

  megamanxConfig = self.darwinConfigurations.MegamanX.config;
  megamanxAuthDaemon = megamanxConfig.launchd.daemons."tailscale-autoconnect" or {};
  megamanxAuthScript = megamanxAuthDaemon.command or "";
  megamanxAuthAdapterValid =
    !(megamanxConfig.services.tailscale.enable or false)
    && !(megamanxConfig.launchd.daemons ? tailscaled)
    && !(megamanxConfig.launchd.daemons ? "tailscale-autoconnect");

  megamanxServeMapping = (megamanxConfig.myConfig.tailscale.serve or {}).bifrost or {};
  megamanxServeDaemon = megamanxConfig.launchd.daemons."tailscale-serve-bifrost" or {};
  megamanxServeScript = megamanxServeDaemon.command or "";
  megamanxServeValid =
    megamanxServeMapping
    == {}
    && !(megamanxConfig.launchd.daemons ? tailscale-serve-bifrost);
  # Lydia exposes the OpenClaw gateway on the LAN via direct HTTP, binding the
  # gateway to all interfaces (0.0.0.0) and disabling Tailscale Serve.
  lydiaConfig = self.darwinConfigurations.Lydia.config;
  lydiaOpenclaw = lydiaConfig.home-manager.users.monkey.programs.openclaw;
  lydiaTailscaleValid =
    lydiaConfig.myConfig.tailscale.enable
    && (lydiaConfig.myConfig.tailscale.serve or {}) == {}
    && !(builtins.hasAttr "tailscale-serve-openclaw" lydiaConfig.launchd.daemons)
    && lydiaOpenclaw.config.gateway.bind == "lan"
    && lydiaOpenclaw.config.gateway.tailscale.mode == "off"
    && lydiaOpenclaw.config.gateway.controlUi.allowedOrigins
    == [
      "http://lydia.home.buildingbananas.com:18789"
      "http://192.168.1.62:18789"
      "http://localhost:18789"
      "http://127.0.0.1:18789"
    ];

  megamanxBifrostAuth = megamanxConfig.myConfig.bifrost.auth;
  megamanxBifrostSecrets = megamanxConfig.myConfig.onepassword.secrets;
  megamanxBifrostZeroKey = lib.attrByPath ["additionalVirtualKeys" "zero"] {} megamanxBifrostAuth;
  megamanxBifrostZeroSecret = megamanxBifrostSecrets.bifrostZeroApiKey or {};
  megamanxBifrostLanAuthValid =
    !(megamanxConfig.myConfig.tailscale.enable or false)
    && megamanxConfig.myConfig.bifrost.host == "0.0.0.0"
    && megamanxBifrostAuth.enable
    && megamanxBifrostAuth.adminUsernameFile == "/var/run/bifrost-admin-username"
    && megamanxBifrostAuth.adminPasswordFile == "/var/run/bifrost-admin-password"
    && megamanxBifrostAuth.setupTokenFile == "/var/run/bifrost-setup-token"
    && (megamanxBifrostAuth.disableAuthOnInference or false)
    && megamanxBifrostAuth.virtualKey.valueFile == "/var/run/bifrost-openchamber-api-key"
    && megamanxBifrostAuth.virtualKey.providers == ["omlx" "opencode-go"]
    && (megamanxBifrostZeroKey.id or null) == "zero-opencode"
    && (megamanxBifrostZeroKey.name or null) == "Zero OpenCode"
    && (megamanxBifrostZeroKey.valueFile or null) == "/var/run/bifrost-zero-api-key"
    && (megamanxBifrostZeroKey.providers or []) == ["omlx" "opencode-go"]
    && megamanxConfig.myConfig.onepassword.defaultVault == "Opnix"
    && megamanxBifrostSecrets.bifrostAdminUsername.reference == "Bifrost Admin/username"
    && megamanxBifrostSecrets.bifrostAdminPassword.reference == "Bifrost Admin/password"
    && megamanxBifrostSecrets.bifrostSetupToken.reference == "Bifrost Setup Token/credential"
    && megamanxBifrostSecrets.bifrostOpenChamberApiKey.reference == "Bifrost OpenChamber API Key/credential"
    && (megamanxBifrostZeroSecret.reference or null) == "Bifrost Zero API Key/credential"
    && (megamanxBifrostZeroSecret.path or null) == "/var/run/bifrost-zero-api-key";

  darwinScriptChecks =
    if pkgs.stdenv.hostPlatform.isDarwin
    then ''
      AUTH_SCRIPT=${lib.escapeShellArg megamanxAuthScript}
      AUTH_HELPER=${lib.escapeShellArg ../scripts/tailscale-darwin-autoconnect.sh}
      SERVE_SCRIPT=${lib.escapeShellArg megamanxServeScript}
      ${pkgs.bash}/bin/bash -n "$AUTH_SCRIPT"
      ${pkgs.bash}/bin/bash -n "$AUTH_HELPER"
      ${pkgs.bash}/bin/bash -n "$SERVE_SCRIPT"
      if grep -qF 'tailscale-darwin-autoconnect.sh' "$AUTH_SCRIPT" \\
        && grep -qF '/tmp/devenv-tailscale-auth-key' "$AUTH_SCRIPT" \\
        && grep -q 'NeedsLogin' "$AUTH_HELPER" \\
        && grep -q 'Starting|NoState' "$AUTH_HELPER" \\
        && grep -q 'unsupported' "$AUTH_HELPER" \\
        && grep -q 'tailscale_bin.*up' "$AUTH_HELPER" \\
        && grep -q 'rm -f' "$AUTH_HELPER"; then
        echo "  Darwin auth adapter delegates to the tested fail-closed state helper: OK"
      else
        echo "FAIL: Darwin auth adapter must use the bounded fail-closed helper"; exit 1
      fi
      if grep -q 'tailscale ip -4' "$SERVE_SCRIPT" \\
        && grep -q 'http://127.0.0.1:8081/v1/models' "$SERVE_SCRIPT" \\
        && grep -q 'tailscale serve --bg --http=8081' "$SERVE_SCRIPT" \\
        && grep -q 'http://127.0.0.1:8081' "$SERVE_SCRIPT" \\
        && ! grep -q 'tailscale funnel' "$SERVE_SCRIPT"; then
        echo "  Tailscale Serve waits for readiness and remains tailnet-only: OK"
      else
        echo "FAIL: Serve script must wait for readiness and must not configure Funnel"; exit 1
      fi
      echo "  generated Darwin service scripts parse: OK"
    ''
    else ''
      echo "  Darwin launchd script contents are validated on Darwin runners"
    '';

  machineSummary = item: "${item.name}: catalog.enable=${toString (item.catalogPolicy.enable or false)}, config.enable=${toString item.configuredPolicy.enable}, catalog.tags=${builtins.toJSON (item.catalogPolicy.authKeyTags or [])}, config.tags=${builtins.toJSON (item.configuredPolicy.authKeyTags or [])}, staticSecret=${toString item.staticKeyConfigured}";
  minimalNixosBase =
    (lib.evalModules {
      modules =
        stubs.base
        ++ stubs.nixosService
        ++ [
          {
            options.system.autoUpgrade = lib.mkOption {
              type = lib.types.anything;
              default = {};
            };
            options.virtualisation = lib.mkOption {
              type = lib.types.anything;
              default = {};
            };
            options.assertions = lib.mkOption {
              type = lib.types.listOf lib.types.anything;
              default = [];
            };
            options.systemd.timers = lib.mkOption {
              type = lib.types.attrsOf lib.types.anything;
              default = {};
            };
            config.myConfig.users = [];
          }
          ../modules/nixos/base.nix
        ];
    }).config;
  minimalNixosTailscaleService = (minimalNixosBase.systemd.services or {}).tailscale-autoconnect or {};
  minimalNixosDoesNotEnableTailscale =
    !(minimalNixosTailscaleService ? script)
    && !(minimalNixosBase.services.tailscale.enable or false);
  report = lib.concatMapStringsSep "\n" machineSummary enabledMachines;
  enrollmentGuide = builtins.readFile ../docs/how-to/enroll-megamanx-in-tailscale.md;
  llmStackReference = builtins.readFile ../docs/reference/llm-stack.md;
  enrollmentGuideUsesOAuthFlow =
    lib.hasInfix "devenv tasks run machines:plan" enrollmentGuide
    && lib.hasInfix "devenv tasks run machines:apply" enrollmentGuide
    && lib.hasInfix "deployment-generated Tailscale OAuth key flow" enrollmentGuide
    && lib.hasInfix "NeedsLogin" enrollmentGuide
    && lib.hasInfix "tag:home-lab" enrollmentGuide
    && !(lib.hasInfix "sudo tailscale up" enrollmentGuide)
    && !(lib.hasInfix "sudo /run/current-system/sw/bin/tailscale up" enrollmentGuide);
  enrollmentGuideExplainsCurrentMegamanXPolicy =
    lib.hasInfix "MegamanX is intentionally Tailscale-disabled" enrollmentGuide
    && lib.hasInfix "Bifrost is reached over the LAN" enrollmentGuide;
  llmStackHasNoStaleMegamanXTailscaleInstructions =
    lib.hasInfix "MegamanX intentionally remains" llmStackReference
    && lib.hasInfix "Tailscale-disabled" llmStackReference
    && !(lib.hasInfix "If Tailscale has not authenticated MegamanX yet" llmStackReference)
    && !(lib.hasInfix "node-exporter service deliberately waits for a Tailscale" llmStackReference);
in {
  tailscaleGatewayPolicy = pkgs.runCommand "test-tailscale-gateway-policy" {} ''
    echo "=== Checking Drlight Tailscale gateway policy ==="
    if ${lib.boolToString gatewayCatalogValid}; then
      echo "  Drlight and Lydia are the only Tailscale-enabled machines: OK"
    else
      echo "FAIL: only Drlight and Lydia may have Tailscale enabled"
      exit 1
    fi
    if ${lib.boolToString nonDrlightServeDisabled}; then
      echo "  non-Drlight Tailscale Serve mappings are removed: OK"
    else
      echo "FAIL: non-Drlight machines must not retain Tailscale Serve mappings"
      exit 1
    fi
    if ${lib.boolToString (drlightLanMirrorsTailnetTcp && drlightLanMirrorsTailnetUdp)}; then
      echo "  Drlight mirrors Tailscale-only firewall ports onto eno1: OK"
    else
      echo "FAIL: Drlight LAN firewall must mirror Tailscale-only ports"
      exit 1
    fi
    if ${lib.boolToString drlightLanPortsNotGlobal}; then
      echo "  Drlight gateway ports remain non-global: OK"
    else
      echo "FAIL: Drlight gateway ports must not be opened globally"
      exit 1
    fi
    if ${lib.boolToString drlightNodeExporterLanEnabled}; then
      echo "  Drlight node exporter is reachable on the LAN: OK"
    else
      echo "FAIL: Drlight node exporter must allow eno1"
      exit 1
    fi
    if ${lib.boolToString (builtins.elem "eno1" (drlightDnsmasq.interface or []) && builtins.elem "tailscale0" (drlightDnsmasq.interface or []))}; then
      echo "  Drlight DNS listens on LAN and Tailscale: OK"
    else
      echo "FAIL: Drlight DNS must listen on eno1 and tailscale0"
      exit 1
    fi
    if ${lib.boolToString lydiaTailscaleValid}; then
      echo "  Lydia runs the OpenClaw gateway on LAN with Tailscale disabled: OK"
    else
      echo "FAIL: Lydia must bind the OpenClaw gateway to LAN and keep Tailscale disabled"
      exit 1
    fi
    touch $out
  '';

  tailscaleDarwinAutoconnect =
    pkgs.runCommand "test-tailscale-darwin-autoconnect" {
      nativeBuildInputs = [pkgs.bash pkgs.coreutils];
    } ''
      TAILSCALE_DARWIN_AUTH_SCRIPT=${lib.escapeShellArg ../scripts/tailscale-darwin-autoconnect.sh} \
        ${pkgs.bash}/bin/bash ${../tests/test-tailscale-darwin-autoconnect.sh}
      touch $out
    '';

  tailscaleEnrollmentPolicy = pkgs.runCommand "test-tailscale-enrollment-policy" {} ''
    echo "=== Checking catalogued Tailscale enrollment policy ==="
    if ${lib.boolToString minimalNixosDoesNotEnableTailscale}; then
      echo "  minimal NixOS base safely leaves the optional Tailscale role disabled: OK"
    else
      echo "FAIL: the NixOS base must tolerate absent Tailscale policy"
      exit 1
    fi
    ${lib.concatMapStringsSep "\n" (item: ''
        if ${lib.boolToString (machinePolicyValid item)}; then
          echo "  ${item.name} uses catalogued OAuth enrollment policy: OK"
        else
          echo "FAIL: ${item.name} does not match the catalogued OAuth enrollment policy"
          echo "${lib.escapeShellArg (machineSummary item)}"
          exit 1
        fi
      '')
      enabledMachines}
    if ${lib.boolToString armServerDisabled}; then
      echo "  type-server-arm remains Tailscale-disabled: OK"
    else
      echo "FAIL: type-server-arm must remain Tailscale-disabled"
      exit 1
    fi
    if ${lib.boolToString zeroAuthAdapterValid}; then
      echo "  Drlight keeps the idempotent deployment-key adapter: OK"
    else
      echo "FAIL: NixOS must use the deployment key only when disconnected"
      exit 1
    fi
    if ${lib.boolToString megamanxAuthAdapterValid}; then
      echo "  MegamanX has no Tailscale daemon or auth adapter: OK"
    else
      echo "FAIL: Darwin needs a privileged launchd OAuth adapter"
      exit 1
    fi
    if ${lib.boolToString megamanxServeValid}; then
      echo "  MegamanX has no obsolete Tailscale Serve mapping: OK"
    else
      echo "FAIL: Tailscale policy must own Bifrost's tailnet-only Serve mapping"
      exit 1
    fi
    if ${lib.boolToString megamanxBifrostLanAuthValid}; then
      echo "  MegamanX Bifrost is authenticated and Tailscale-disabled: OK"
    else
      echo "FAIL: MegamanX Bifrost must use authenticated all-interface LAN access without Tailscale"
      exit 1
    fi
    NIXOS_AUTH_SCRIPT=${lib.escapeShellArg zeroAuthScript}
    printf '%s\\n' "$NIXOS_AUTH_SCRIPT" > ./tailscale-autoconnect.sh
    ${pkgs.bash}/bin/bash -n ./tailscale-autoconnect.sh
    echo "  generated NixOS auth script parses: OK"

    printf '%s\\n' ${lib.escapeShellArg unknownStatusScript} > "$TMPDIR/unknown-status.sh"
    ${pkgs.gnused}/bin/sed -e 's|^status=.*|status=unknown|' -e 's|^sleep 2$|:|' -e 's|^[[:space:]]*.*tailscale up .*|echo up >> "$TAILSCALE_CALLS"|' "$TMPDIR/unknown-status.sh" > "$TMPDIR/mock-auth.sh"
    if ! grep -q '^status=unknown$' "$TMPDIR/mock-auth.sh" || ! grep -q '^echo up' "$TMPDIR/mock-auth.sh"; then
      echo "FAIL: could not prepare deterministic unknown-status script"; exit 1
    fi
    touch "$TMPDIR/auth-key"
    set +e
    TAILSCALE_CALLS="$TMPDIR/tailscale-calls" \
      PATH=${lib.makeBinPath [mockSleep]}:"$PATH" \
      ${pkgs.bash}/bin/bash "$TMPDIR/mock-auth.sh" >"$TMPDIR/stdout" 2>"$TMPDIR/stderr"
    auth_status=$?
    set -e
    unknown_status_failures=0
    if [ "$auth_status" -eq 0 ]; then
      echo "FAIL: unknown Tailscale status must fail closed"
      unknown_status_failures=1
    fi
    if [ ! -f "$TMPDIR/auth-key" ]; then
      echo "FAIL: unknown Tailscale status consumed the staged auth key"
      unknown_status_failures=1
    fi
    if [ -f "$TMPDIR/tailscale-calls" ] && grep -q '^up' "$TMPDIR/tailscale-calls"; then
      echo "FAIL: unknown Tailscale status attempted tailscale up"
      unknown_status_failures=1
    fi
    if [ "$unknown_status_failures" -ne 0 ]; then
      exit 1
    fi
    echo "  unknown Tailscale status preserves the key and skips auth: OK"
    if ${lib.boolToString enrollmentGuideUsesOAuthFlow}; then
      echo "  MegamanX guide documents named OAuth enrollment without manual key auth: OK"
    else
      echo "FAIL: MegamanX guide must document named plan/apply OAuth enrollment and omit manual auth"
      exit 1
    fi
    if ${lib.boolToString enrollmentGuideExplainsCurrentMegamanXPolicy}; then
      echo "  guide explains the current LAN Bifrost path and disabled Tailscale policy: OK"
    else
      echo "FAIL: guide must state that MegamanX stays Tailscale-disabled and Bifrost uses LAN"
      exit 1
    fi
    if ${lib.boolToString llmStackHasNoStaleMegamanXTailscaleInstructions}; then
      echo "  LLM reference does not direct users to enroll MegamanX: OK"
    else
      echo "FAIL: LLM reference must not recommend enabling Tailscale on MegamanX"
      exit 1
    fi
    ${darwinScriptChecks}
    echo "${lib.escapeShellArg report}"
    touch $out
  '';
}
