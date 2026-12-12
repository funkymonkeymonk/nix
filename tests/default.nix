# Nix-based Tests for Foundation
# These tests use nix eval and can run in CI
{
  pkgs,
  self ? null,
  inputs ? {},
  ...
}: let
  # Test utilities
  testPackages = import ./test-packages.nix {inherit pkgs;};
  testDevenvPackages = import ./test-devenv-packages.nix {inherit pkgs;};
  testOverlayPackages = import ./test-overlay-packages.nix {inherit pkgs;};
  testCrossPlatformGuards = import ./test-cross-platform-guards.nix {inherit pkgs;};
  testRoles = import ./test-roles.nix {inherit pkgs;};
  testCoverage = import ./test-coverage.nix {inherit pkgs;};
  testSkills = import ./test-skills.nix {
    inherit pkgs;
    skillsRepo = inputs.personal-skills;
  };
  testSkillsSource = import ./test-skills-source.nix {inherit pkgs;};
  testCanonicalSkillsInstall = import ./test-skills-canonical-install.nix {
    inherit pkgs;
    skillsRepo = inputs.personal-skills;
  };
  testEmail = import ./test-email.nix {inherit pkgs;};
  testMotd = import ./test-motd.nix {inherit pkgs;};
  testSketchybarRemoved = import ./test-sketchybar-removed.nix {inherit pkgs;};
  testHomeManager = import ./test-home-manager.nix {inherit pkgs;};
  testAgentUser = import ./test-agent-user.nix {inherit pkgs;};
  testWorkspaceSwitch = import ./test-workspace-switch.nix {inherit pkgs;};
  testSwitchTask = import ./test-switch-task.nix {inherit pkgs;};
  testFlakeUpdate = import ./test-flake-update.nix {inherit pkgs;};
  testLlmClient = import ./test-llm-client.nix {inherit pkgs;};
  testGitEnable = import ./test-git-enable.nix {inherit pkgs;};
  testObsidian = import ./test-obsidian.nix {inherit pkgs;};
  testOmlx = import ./test-omlx.nix {inherit pkgs;};
  testUltraMediaCleanup = import ./test-ultra-media-cleanup.nix {inherit pkgs;};
  testUltraMediaSpaceGuard = import ./test-ultra-media-space-guard.nix {inherit pkgs;};
  testMediaAppReconciliation = import ./test-media-app-reconciliation.nix {inherit pkgs;};
  testMediaLibraryStatus = import ./test-media-library-status.nix {inherit pkgs;};
  testDevenvGrafanaSkills = import ./test-devenv-grafana-skills.nix {inherit pkgs;};

  testClaudeCode = import ./test-claude-code.nix {inherit pkgs;};
  testPi = import ./test-pi.nix {inherit pkgs;};
  testBifrost = import ./test-bifrost.nix {inherit pkgs inputs;};
  testBifrostVkCreation = import ./test-bifrost-vk.nix {inherit pkgs inputs;};
  testBifrostSetupToken = import ./test-bifrost-setup-token.nix {inherit pkgs inputs;};
  testCaddy = import ./test-caddy.nix {inherit pkgs;};
  testSearxng = import ./test-searxng.nix {inherit pkgs;};
  testLume = import ./test-lume.nix {inherit pkgs;};
  testObservability = import ./test-observability.nix {inherit pkgs;};
  testTemporal = import ./test-temporal.nix {inherit pkgs;};
  testNixosModules = import ./test-nixos-modules.nix {inherit pkgs;};
  testDocker = import ./test-docker.nix {inherit pkgs;};
  testLoki = import ./test-loki.nix {inherit pkgs;};
  testVector = import ./test-vector.nix {inherit pkgs;};
  testAlertmanager = import ./test-alertmanager.nix {inherit pkgs;};
  testGrafana = import ./test-grafana.nix {inherit pkgs self;};
  testLogAggregator = import ./test-log-aggregator.nix {inherit pkgs self;};
  testNixosObservability = import ./test-nixos-observability.nix {inherit pkgs self;};
  testServerArchetypes = import ./test-server-archetypes.nix {inherit pkgs self inputs;};
  testMediaCenterArchetype = import ./test-media-center-archetype.nix {inherit pkgs self inputs;};
  testDrlightMediaIndexers = import ./test-drlight-media-indexers.nix {inherit pkgs self;};
  testDrlightOnePacerr = import ./test-drlight-onepacerr.nix {inherit pkgs self;};
  testZero = import ./test-zero.nix {inherit pkgs self;};
  testCoreBootstrap = import ./test-phase5-core-bootstrap.nix {inherit pkgs self inputs;};
  testPhase3Zero = import ./test-phase3-zero.nix {inherit pkgs self inputs;};
  testLydiaMigration = import ./test-lydia-migration.nix {inherit pkgs self inputs;};
  testPhase2Cattle = import ./test-phase2-cattle.nix {inherit pkgs self;};
  testLibrary =
    if self != null
    then import ./test-library.nix {inherit pkgs self;}
    else {};
  testMkUser = import ./test-mk-user.nix {inherit pkgs;};
  testFlakeModule = import ./test-flake-module.nix {inherit pkgs;};
  testNixUnitRunner = import ./test-nix-unit-runner.nix {inherit pkgs;};
  testDevBaseMigration = import ./test-dev-base-migration.nix {inherit pkgs;};
  testMachinesFoundation = import ./test-machines-foundation.nix {inherit pkgs inputs;};
  testBinaryCache = import ./test-binary-cache.nix {inherit pkgs self;};
  testMachinesInventory = import ./test-machines-inventory.nix {inherit pkgs self inputs;};
  testNixosGarbageCollection = import ./test-nixos-garbage-collection.nix {inherit pkgs;};
  testMachineCatalogConstructor = import ./test-machine-catalog-constructor.nix {inherit pkgs;};
  testMachineGeneratedCatalog = import ./test-machine-generated-catalog.nix {inherit pkgs;};
  testMachineWizardOptions = import ./test-machine-wizard-options.nix {inherit pkgs;};
  testMachineScaffold = import ./test-machine-scaffold.nix {inherit pkgs inputs;};
  testObservabilityInventory = import ./test-observability-inventory.nix {inherit pkgs inputs;};
  testMachineOps = import ./test-machine-ops.nix {inherit pkgs inputs;};
  testTailscaleConfig = import ./test-tailscale-config.nix {inherit pkgs self inputs;};
  testInstallerReady = import ./test-installer-ready.nix {inherit pkgs self;};
  testSshAuthorizedKeys = import ./test-ssh-authorized-keys.nix {inherit pkgs self;};
  testSshBuilders = import ./test-ssh-builders.nix {inherit pkgs self inputs;};
  testSshHostKeyFingerprint = import ./test-ssh-host-key-fingerprint.nix {inherit pkgs self;};
  testTailscaleOauthAuthKey = import ./test-tailscale-oauth-authkey.nix {inherit pkgs;};
  testEmailOptionOwnership = import ./test-email-option-ownership.nix {inherit pkgs;};
  testSkillsOptionOwnership = import ./test-skills-option-ownership.nix {inherit pkgs;};
  testAgentOptionOwnership = import ./test-agent-option-ownership.nix {inherit pkgs;};
  testRoleOptionOwnership = import ./test-role-option-ownership.nix {inherit pkgs;};
  testOptionsDoc =
    if self != null
    then import ./test-options-doc.nix {inherit pkgs self;}
    else {};
  installerSourceRepo = builtins.path {
    path = ../.;
    name = "installer-source-repo";
  };
  installerSourceTest =
    pkgs.runCommand "test-installer-source" {
      nativeBuildInputs = [pkgs.bash pkgs.coreutils pkgs.gnugrep];
    } ''
      ${pkgs.bash}/bin/bash ${installerSourceRepo}/tests/test-installer.sh
      touch $out
    '';
  # VM tests only available on x86_64-linux (NixOS testing framework)
  inherit (pkgs.stdenv.hostPlatform) isLinux;
  # VM checks defined by tests/vm/default.nix are Linux-only and are merged
  # into this check set below, including vm-ssh-target.
  vmTests =
    if isLinux && self != null
    then import ./vm {inherit pkgs self;}
    else {};
  # mkRoleVmTest generator tests: build their own x86_64-linux pkgs
  # (mirroring flake.nix) so they can run on any host platform, including
  # aarch64-darwin dev machines where tests/vm/default.nix itself is never
  # imported by the block above.
  testVmRoleGenerator =
    if self != null
    then import ./test-vm-role-generator.nix {inherit pkgs self;}
    else {};

  # nix-unit eval-time tests (fast, no derivation builds)
  # Copies the full repo into the build dir so relative imports resolve.
  nix-unit-tests = let
    src = builtins.path {
      path = ../.;
      name = "source";
    };
  in
    pkgs.runCommand "nix-unit-tests"
    {
      nativeBuildInputs = [pkgs.nix-unit pkgs.nix];
      NIX_PATH = "nixpkgs=${pkgs.path}";
    }
    ''
      cp -r ${src} source
      export HOME=$(mktemp -d)
      nix-unit source/tests/nix-unit-tests.nix --eval-store "$HOME"
      touch $out
    '';
in
  {
    # nix-unit eval-time tests (fast, no derivation builds)
    inherit nix-unit-tests;
    nix-unit-runner = testNixUnitRunner.nixUnitRunner;
    dev-base-migration = testDevBaseMigration.devBaseMigration;
    machines-secret-profiles = testMachinesFoundation.machinesSecretProfiles;
    binary-cache-configuration = testBinaryCache.binaryCacheConfiguration;
    machines-inventory = testMachinesInventory.machinesInventory;
    drlight-facter-report = testMachinesInventory.drlightFacterReportTest;
    machine-catalog-constructor = testMachineCatalogConstructor.catalogMachineConstructor;
    machine-generated-catalog = testMachineGeneratedCatalog.machineGeneratedCatalog;
    nixos-garbage-collection-evaluation = testNixosGarbageCollection.evaluationTest;
    nixos-generation-retention-behavior = testNixosGarbageCollection.behaviorTest;
    machine-wizard-options = testMachineWizardOptions;
    machine-scaffold = testMachineScaffold.machineScaffold;
    observability-inventory = testObservabilityInventory.observabilityInventory;
    machines-ops = testMachineOps.machineOps;
    machines-secretspec-empty-profiles = testMachineOps.secretspecEmptyProfiles;
    installer-ready = testInstallerReady.installerReady;
    installer-source = installerSourceTest;
    ssh-authorized-keys = testSshAuthorizedKeys;
    ssh-builders = testSshBuilders.sshBuilders;
    ssh-host-key-fingerprint = testSshHostKeyFingerprint.sshHostKeyFingerprint;
    tailscale-oauth-auth-key = testTailscaleOauthAuthKey.tailscaleOauthAuthKey;
    tailscale-darwin-autoconnect = testTailscaleConfig.tailscaleDarwinAutoconnect;
    tailscale-enrollment-policy = testTailscaleConfig.tailscaleEnrollmentPolicy;
    tailscale-gateway-policy = testTailscaleConfig.tailscaleGatewayPolicy;
    email-option-ownership = testEmailOptionOwnership.emailOptionOwnership;
    skills-option-ownership = testSkillsOptionOwnership.skillsOptionOwnership;
    agent-option-ownership = testAgentOptionOwnership.agentOptionOwnership;
    role-option-ownership = testRoleOptionOwnership.roleOptionOwnership;

    # Package availability tests
    devenv-packages = testDevenvPackages;
    core-packages = testPackages.corePackagesTest;
    foundation-packages = testPackages.foundationPackagesTest;
    ste-linter-package = testPackages.steLinterPackageTest;

    # Overlay package build tests (rtk, yaks, pi-coding-agent, bigcodebench, evalscope)
    overlay-qwen4-4bit = testOverlayPackages.qwen4PackageTest;
    overlay-rtk = testOverlayPackages.rtkPackageTest;
    overlay-jj-hooks = testOverlayPackages.jjHooksPackageTest;
    overlay-jellyfin-webhook-plugin = testOverlayPackages.jellyfinWebhookPluginPackageTest;
    overlay-yaks = testOverlayPackages.yaksPackageTest;
    overlay-pi-coding-agent = testOverlayPackages.piCodingAgentPackageTest;
    overlay-bigcodebench = testOverlayPackages.bigcodebenchPackageTest;
    overlay-evalscope = testOverlayPackages.evalscopePackageTest;
    overlay-openai-evals = testOverlayPackages.openaiEvalsPackageTest;

    # Benchmark package build tests (HumanEval + MBPP)
    overlay-humaneval-mbpp = testOverlayPackages.humanevalMbppPackageTest;

    # Cross-platform option guard tests (Darwin vs Linux branches in role modules)
    cross-platform-desktop-guard = testCrossPlatformGuards.crossPlatformDesktopGuardTest;
    cross-platform-entertainment-guard = testCrossPlatformGuards.crossPlatformEntertainmentGuardTest;
    cross-platform-creative-control = testCrossPlatformGuards.crossPlatformCreativeControlTest;

    # Configuration validation tests
    config-validation = testPackages.configValidationTest;
    nixos-docker-config = testDocker.dockerNixosConfigTest;

    # Option validation tests
    foundation-options = testPackages.foundationOptionsTest;

    # Per-role tests (all combined into one derivation for CI speed)
    all-role-tests = testRoles.allRoleTests;

    # Skills tests
    skills-public-input = testSkillsSource.publicRepositoryInputIsDeclared;
    skills-source-installation = testSkillsSource.sourceSkillsReplaceManifestSkills;
    skills-no-runtime-installer = testSkillsSource.activationInstallerIsRemoved;
    skills-manifest-metadata = testSkills.manifestValidationTest;
    skills-all-repository-skills = testSkills.repositoryInstallationTest;

    # Canonical skill install location tests (~/.agents/skills/<name>)
    skills-canonical-install-writes-agents-skills = testCanonicalSkillsInstall.canonicalInstallWritesAgentsSkillsTest;
    skills-canonical-install-gated-on-empty-roles = testCanonicalSkillsInstall.canonicalInstallGatedOnEmptyRolesTest;
    skills-canonical-install-gated-on-non-consumer-roles = testCanonicalSkillsInstall.canonicalInstallGatedOnNonConsumerRolesTest;
    skills-canonical-install-enabled-for-developer = testCanonicalSkillsInstall.canonicalInstallEnabledForDeveloperRoleTest;
    skills-opencode-no-longer-writes-own-dirs = testCanonicalSkillsInstall.opencodeNoLongerWritesOwnSkillDirsTest;
    skills-opencode-legacy-commands-removed = testCanonicalSkillsInstall.opencodeLegacySkillCommandsAreRemovedTest;
    skills-pi-no-longer-writes-manifest-dirs = testCanonicalSkillsInstall.piNoLongerWritesManifestSkillDirsTest;
    skills-agent-skills-path-canonical = testCanonicalSkillsInstall.agentSkillsPathPointsAtCanonicalLocationTest;

    # Coverage tracking
    module-coverage = testCoverage.moduleCoverageTest;

    # MOTD shell script tests
    motd-image-fetch = testMotd.motdImageFetch;

    # Email module tests
    email-agent-options = testEmail.emailAgentOptionsTest;
    email-backup-options = testEmail.emailBackupOptionsTest;
    email-custom-options = testEmail.emailCustomOptionsTest;
    email-composition = testEmail.emailCompositionTest;
    email-backup-scripts = testEmail.emailBackupScriptsTest;
    email-separation = testEmail.emailSeparationTest;

    # 1Password guard and config output tests
    onepassword-guard = testPackages.onepasswordGuardTest;
    onepassword-config-output = testPackages.onepasswordConfigOutputTest;

    # Structural / deduplication tests
    zsh-enable-single-location = testPackages.zshEnableSingleLocationTest;

    # bfcl benchmark package metadata (see comment on the test itself for
    # why this doesn't force a full build)
    bfcl-package-metadata = testPackages.bfclPackageMetadataTest;

    # Sketchybar removal regression tests (module was removed — see AGENTS.md history)
    sketchybar-module-removed = testSketchybarRemoved.sketchybarModuleRemovedTest;
    sketchybar-options-removed = testSketchybarRemoved.sketchybarOptionsRemovedTest;
    sketchybar-wiring-removed = testSketchybarRemoved.sketchybarWiringRemovedTest;

    # Service module tests
    temporal-options = testTemporal.temporalOptionsTest;

    # Home-manager module tests
    opencode-options = testHomeManager.opencodeOptionsTest;
    opencode-custom-options = testHomeManager.opencodeCustomOptionsTest;
    opencode-bifrost-defaults = testHomeManager.opencodeBifrostDefaultsTest;
    opencode-v2-bifrost-provider = testHomeManager.opencodeV2BifrostProviderTest;
    opencode-secret-owner = testHomeManager.opencodeSecretOwnerTest;
    opencode-provider-opnix-url = testHomeManager.opencodeProviderOpnixUrlTest;
    shell-aliases = testHomeManager.shellAliasesTest;
    onepassword-ssh-agent-config = testHomeManager.onepasswordSshAgentConfigTest;
    ssh-github-config = testHomeManager.sshGitHubConfigTest;

    # Workspace-aware switch shell function tests
    workspace-switch = testWorkspaceSwitch.workspaceSwitchTest;
    switch-task = testSwitchTask.switchTaskTest;

    # Aerospace option tests
    aerospace-options = testHomeManager.aerospaceOptionsTest;
    aerospace-custom-options = testHomeManager.aerospaceCustomOptionsTest;

    # LLM client module tests
    llm-client-opencode = testLlmClient.llmClientOpencodeTest;
    llm-client-claude = testLlmClient.llmClientClaudeTest;
    llm-client-pi = testLlmClient.llmClientPiTest;
    llm-client-custom-host = testLlmClient.llmClientCustomHostTest;
    llm-client-no-ai-roles = testLlmClient.llmClientNoAiRolesTest;

    # Git configuration tests
    git-enable = testGitEnable.gitEnableSimpleTest;
    git-settings-exist = testGitEnable.gitSettingsExistTest;
    git-commit-signing = testGitEnable.gitCommitSigningExistsTest;
    git-config-generation = testGitEnable.gitConfigGenerationTest;
    git-user-config = testGitEnable.gitUserConfigTest;

    # Obsidian option tests
    obsidian-options = testObsidian.obsidianOptionsTest;
    obsidian-custom-options = testObsidian.obsidianCustomOptionsTest;

    # oMLX Darwin boot service and deliberately managed Homebrew fallback
    omlx-custom-kernel-homebrew = testOmlx.omlxCustomKernelHomebrewTest;
    omlx-boot-daemon = testOmlx.omlxBootDaemonTest;
    omlx-metal-toolchain-mount-boot-daemon = testOmlx.metalToolchainMountDaemonTest;
    omlx-homebrew-update-policy = testOmlx.omlxHomebrewUpdatePolicyTest;

    # NixOS module option tests
    typed-attrs-options = testNixosModules.typedAttrsOptionsTest;

    # Zero target tests
    zero-steam-sdl-hidapi-env = testZero.zeroSteamSdlHidapiEnvTest;
    zero-steam-library-mount = testZero.zeroSteamLibraryMountTest;
    zero-tailscale-no-opnix-dep = testZero.zeroTailscaleNoOpnixDepTest;
    zero-tailscale-no-env-var = testZero.zeroTailscaleNoEnvVarTest;
    zero-tailscale-secret-file = testZero.zeroTailscaleSecretFileTest;
    zero-tailscale-missing-oauth-key = testZero.zeroTailscaleMissingOAuthKeyTest;
    zero-tailscale-oauth-config = testZero.zeroTailscaleOAuthConfigTest;
    zero-home-secret-ownership = testZero.zeroHomeManagerSecretOwnershipTest;
    zero-hardware-packages = testZero.zeroHardwarePackagesTest;
    zero-media-config-not-enabled = testZero.zeroNoMediaConfigTest;
    zero-cloud-only-config = testZero.zeroCloudOnlyConfigTest;
    zero-pi-provider-package = testZero.zeroPiProviderPackageTest;
    zero-sunshine-caddy-proxy = testZero.zeroSunshineCaddyProxyTest;
    zero-sunshine-lan-pairing = testZero.zeroSunshineLanPairingTest;
    zero-sunshine-user-restart = testZero.zeroSunshineUserRestartTest;
    zero-nix-remote-builder = testZero.zeroNixRemoteBuilderTest;
    media-center-archetype = testMediaCenterArchetype.mediaCenterArchetypeTest;
    drlight-media-management = testMediaCenterArchetype.drlightMediaManagementTest;
    drlight-media-indexers = testDrlightMediaIndexers.drlightMediaIndexersTest;
    drlight-onepacerr = testDrlightOnePacerr.drlightOnePacerrTest;
    media-app-api-reconciliation = testMediaAppReconciliation.mediaAppApiReconciliation;
    media-library-status = testMediaLibraryStatus;
    devenv-grafana-skills = testDevenvGrafanaSkills;
    drlight-media-presentation = testMediaCenterArchetype.drlightMediaPresentationTest;
    drlight-media-storage = testMediaCenterArchetype.drlightMediaStorageTest;
    drlight-root-ssh = testMediaCenterArchetype.drlightRootSshTest;
    drlight-no-nixarr-backup = testMediaCenterArchetype.drlightNoNixarrBackupTest;

    # Core and bootstrap configs
    core-bootstrap = testCoreBootstrap.coreBootstrapTest;

    # Phase 3: Real-machine migration — zero v2
    phase3-zero = testPhase3Zero.phase3ZeroTest;
    phase3-zero-flake-parts = testPhase3Zero.phase3ZeroFlakePartsTest;

    lydia-migration = testLydiaMigration.lydiaMigrationTest;

    # library/lib/mk-system.nix builder tests
    mk-darwin-system =
      if testLibrary != {}
      then testLibrary.mkDarwinSystemTest
      else null;
    mk-nixos-system =
      if testLibrary != {}
      then testLibrary.mkNixosSystemTest
      else null;

    # library/lib/mk-user.nix builder tests
    mk-user = testMkUser.mkUserTest;
    mk-user-calling-convention = testMkUser.mkUserCallingConventionTest;

    # library/flake-module.nix shared module args tests
    flake-module-args = testFlakeModule.flakeModuleArgsTest;
    flake-module-library-export = testFlakeModule.flakeModuleLibraryExportTest;

    # agent-user module tests
    agent-user-options = testAgentUser.agentUserOptionsTest;
    agent-user-disabled = testAgentUser.agentUserDisabledTest;
    agent-user-enabled = testAgentUser.agentUserEnabledTest;
    agent-user-custom = testAgentUser.agentUserCustomTest;

    # Claude Code module tests
    claude-code-options = testClaudeCode.claudeCodeOptionsTest;
    claude-code-custom-options = testClaudeCode.claudeCodeCustomOptionsTest;

    # Pi coding agent module tests
    pi-auth-json-initialization = testPi.piAuthJsonInitializationTest;
    pi-options = testPi.piOptionsTest;
    pi-custom-options = testPi.piCustomOptionsTest;
    pi-bifrost-metadata = testPi.piBifrostModelMetadataTest;

    # Flake maintenance task tests
    flake-update-refreshes-fixed-output-hashes = testFlakeUpdate.flakeUpdateRefreshesFixedOutputHashesTest;

    # Bifrost AI gateway module tests
    bifrost-options = testBifrost.bifrostOptionsTest;
    bifrost-custom-options = testBifrost.bifrostCustomOptionsTest;
    bifrost-opencode-go = testBifrost.bifrostOpenCodeGoTest;
    bifrost-anthropic-config = testBifrost.bifrostAnthropicConfigTest;
    bifrost-retry-config = testBifrost.bifrostRetryConfigTest;
    bifrost-package-version = testBifrost.bifrostPackageVersionTest;
    bifrost-session-resolver = testBifrost.bifrostSessionResolverTest;
    bifrost-tailscale-serve = testBifrost.bifrostTailscaleServeTest;
    bifrost-network-auth = testBifrost.bifrostNetworkAuthConfigTest;
    bifrost-vk-creation = testBifrostVkCreation.bifrostVkCreation;
    bifrost-setup-token = testBifrostSetupToken.bifrostSetupToken;

    # Caddy reverse proxy module tests
    caddy-options = testCaddy.caddyOptionsTest;
    caddy-internal-dns = testCaddy.caddyInternalDnsTest;
    caddy-bifrost-local-only = testCaddy.caddyBifrostLocalOnlyTest;
    caddy-custom-options = testCaddy.caddyCustomOptionsTest;

    # SearXNG module tests
    searxng-options = testSearxng.searxngOptionsTest;
    searxng-custom-options = testSearxng.searxngCustomOptionsTest;

    # Lume module tests
    lume-options = testLume.lumeOptionsTest;
    lume-custom-options = testLume.lumeCustomOptionsTest;

    # Observability module tests
    node-exporter-options = testObservability.nodeExporterOptionsTest;
    node-exporter-custom-options = testObservability.nodeExporterCustomOptionsTest;
    node-exporter-listen = testObservability.nodeExporterListenTest;
    node-exporter-tailscale-bind = testObservability.nodeExporterTailscaleBindTest;
    prometheus-options = testObservability.prometheusOptionsTest;
    prometheus-custom-options = testObservability.prometheusCustomOptionsTest;
    prometheus-generated-script = testObservability.prometheusGeneratedScriptTest;
    prometheus-scrape-config = testObservability.prometheusScrapeConfigTest;
    prometheus-alerting-config = testObservability.prometheusAlertingConfigTest;

    # Loki log aggregation module tests
    loki-options = testLoki.lokiOptionsTest;
    loki-custom-options = testLoki.lokiCustomOptionsTest;
    loki-generated-config = testLoki.lokiGeneratedConfigTest;

    # Vector log shipper module tests
    vector-options = testVector.vectorOptionsTest;
    vector-custom-options = testVector.vectorCustomOptionsTest;
    vector-generated-config = testVector.vectorGeneratedConfigTest;
    vector-omlx-globs = testVector.vectorOmlxGlobsTest;
    vector-remote-destination = testVector.vectorRemoteDestinationTest;

    # Alertmanager module tests
    alertmanager-options = testAlertmanager.alertmanagerOptionsTest;
    alertmanager-custom-options = testAlertmanager.alertmanagerCustomOptionsTest;
    alertmanager-null-receiver = testAlertmanager.alertmanagerNullReceiverTest;

    # Native NixOS Grafana module tests
    nixos-grafana-options = testGrafana.nixosGrafanaOptionsTest;
    nixos-grafana-service = testGrafana.nixosGrafanaServiceTest;
    nixos-grafana-datasources = testGrafana.nixosGrafanaDatasourcesTest;
    nixos-grafana-dashboard = testGrafana.nixosGrafanaDashboardTest;
    nixos-grafana-ultra-download-stage-dashboard = testGrafana.nixosGrafanaDownloadStageDashboardTest;
    nixos-grafana-ultra-download-stage-alerting = testGrafana.nixosGrafanaAlertingTest;
    nixos-grafana-secrets = testGrafana.nixosGrafanaSecretsTest;
    nixos-grafana-archetype = testGrafana.nixosGrafanaArchetypeTest;

    # Log aggregator (Vector + Loki) module tests for NixOS
    # (renamed with a nixos- prefix to avoid colliding with the Darwin
    # vector/loki module test names above, which were added independently
    # in a separately-merged PR)
    nixos-vector-options = testLogAggregator.vectorOptionsTest;
    nixos-vector-enabled = testLogAggregator.vectorEnabledTest;
    nixos-vector-custom-endpoint = testLogAggregator.vectorCustomEndpointTest;
    nixos-loki-options = testLogAggregator.lokiOptionsTest;
    nixos-loki-enabled = testLogAggregator.lokiEnabledTest;
    nixos-loki-firewall = testLogAggregator.lokiFirewallTest;
    type-server-log-aggregator = testLogAggregator.typeServerLogAggregatorTest;

    # Drlight Ultra.cc media retention policy tests
    drlight-ultra-media-cleanup = testUltraMediaCleanup.drlightUltraMediaCleanup;
    drlight-ultra-media-space-guard = testUltraMediaSpaceGuard.drlightUltraMediaSpaceGuard;

    # NixOS observability (Prometheus + Alertmanager) module tests
    nixos-prometheus-options = testNixosObservability.prometheusOptionsTest;
    nixos-node-exporter-options = testNixosObservability.nodeExporterOptionsTest;
    nixos-prometheus-enabled = testNixosObservability.prometheusEnabledTest;
    nixos-prometheus-alert-rules = testNixosObservability.prometheusAlertRulesTest;
    nixos-prometheus-alertmanager-wiring = testNixosObservability.prometheusAlertmanagerWiringTest;
    nixos-prometheus-firewall = testNixosObservability.prometheusFirewallTest;
    nixos-alertmanager-options = testNixosObservability.alertmanagerOptionsTest;
    nixos-alertmanager-null-receiver = testNixosObservability.alertmanagerNullReceiverTest;
    type-server-observability = testNixosObservability.typeServerObservabilityTest;
    type-observability-archetype = testNixosObservability.typeObservabilityArchetypeTest;
    central-observability = testNixosObservability.centralObservabilityTest;
    type-server-archetypes = testServerArchetypes.typeServerArchetypeTest;

    # LLM stack integration test

    # Phase 2: Cattle NixOS v2 configs
    phase2-cattle = testPhase2Cattle.phase2CattleTest;
    headless-server-users = testPhase2Cattle.headlessServerUsersTest;

    # mkRoleVmTest generator: structural + binary-resolution tests
    vm-role-generator =
      if testVmRoleGenerator != {}
      then testVmRoleGenerator.vmRoleGeneratorTest
      else null;

    # Auto-generated docs/reference/options.md tests (see
    # scripts/generate-options-doc.nix)
    options-doc-known-option =
      if testOptionsDoc != {}
      then testOptionsDoc.optionsDocKnownOptionTest
      else null;
    options-doc-submodule-recursion =
      if testOptionsDoc != {}
      then testOptionsDoc.optionsDocSubmoduleRecursionTest
      else null;
    options-doc-fresh =
      if testOptionsDoc != {}
      then testOptionsDoc.optionsDocFreshTest
      else null;
  }
  // vmTests
