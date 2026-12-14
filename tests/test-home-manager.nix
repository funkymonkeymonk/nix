# Home-manager module option tests using evalModules
# Tests opencode options, aerospace options, and shell alias structure
{pkgs, ...}: let
  inherit (pkgs) lib;
  stubs = import ./stubs.nix {inherit pkgs;};

  # base stubs: options.nix + hostPlatform + environment + programs + homebrew + pkgs args
  stubModules = stubs.base;

  # aerospace.nix declares myConfig.aerospace and sets services.aerospace +
  # environment.systemPackages — needs services stub on top of base.
  aerospaceStubs = stubs.aerospace;

  # --- aerospace option tests ---

  # Evaluate aerospace with defaults (externalMonitor = null)
  aerospaceDefaults =
    (lib.evalModules {
      modules = aerospaceStubs;
    }).config.myConfig.aerospace;

  # Evaluate aerospace with externalMonitor set
  aerospaceCustom =
    (lib.evalModules {
      modules =
        aerospaceStubs
        ++ [
          {
            config.myConfig.aerospace = {
              externalMonitor = "TEST";
            };
          }
        ];
    }).config.myConfig.aerospace;

  # --- opencode option tests ---

  # Evaluate opencode with defaults
  opencodeDefaults =
    (lib.evalModules {
      modules = stubModules;
    }).config.myConfig.opencode;

  # Evaluate opencode with custom values
  opencodeCustom =
    (lib.evalModules {
      modules =
        stubModules
        ++ [
          {
            config.myConfig.opencode = {
              enable = true;
              model = "claude-3-5-sonnet";
              theme = "dark";
              providers = {
                custom-provider = {
                  name = "My Provider";
                  baseURL = "https://api.example.com/v1";
                };
              };
              extraMcpServers = {
                test-server = {
                  type = "local";
                  command = ["node" "server.js"];
                };
              };
            };
          }
        ];
    }).config.myConfig.opencode;

  # Evaluate the OpenCode role defaults, including its generated Bifrost
  # provider and model discovery configuration.
  opencodeRole =
    (lib.evalModules {
      modules =
        stubs.withRoles
        ++ [
          {
            config.myConfig = {
              roles.opencode.enable = true;
            };
          }
        ];
    }).config.myConfig;

  mkOpencodeHome = myConfig:
    (lib.evalModules {
      modules = [
        {
          options.home = {
            file = lib.mkOption {
              type = lib.types.attrsOf lib.types.anything;
              default = {};
            };
            sessionVariables = lib.mkOption {
              type = lib.types.attrsOf lib.types.str;
              default = {};
            };
          };
          options.programs = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = {};
          };
        }
        {
          config._module.args = {
            inherit pkgs;
            osConfig = {inherit myConfig;};
          };
        }
        ../modules/home-manager/opencode.nix
      ];
    }).config;
  opencodeHome = mkOpencodeHome opencodeRole;
  opencodeV2Role = lib.recursiveUpdate opencodeRole {
    opencode = {
      model = "megamanx-bifrost/opencode-go/gpt-6-luna";
      providers.megamanx-bifrost = {
        name = "MegamanX Bifrost";
        package = "@opencode/ai/providers/openai-compatible";
        npm = null;
        apiKey = null;
        baseURL = "http://megamanx:8081/v1";
        baseURLOpnixItem = "";
        onePasswordItem = "Bifrost Zero API Key/credential";
        dynamicModels = true;
        modelDiscoveryCacheTtlSeconds = 900;
        models."opencode-go/gpt-6-luna".name = "GPT-6 Luna";
      };
    };
  };
  opencodeV2DynamicProvider = let
    dynamicProviderConfig = lib.recursiveUpdate opencodeV2Role.myConfig.opencode.providers.megamanx-bifrost {
      dynamicModels = true;
      modelDiscoveryCacheTtlSeconds = 900;
    };
    dynamicRole = lib.recursiveUpdate opencodeV2Role {
      myConfig.opencode.providers.megamanx-bifrost = dynamicProviderConfig;
    };
  in
    (mkOpencodeHome dynamicRole).programs.opencode.settings;
  opencodeSecretOsConfig = lib.recursiveUpdate opencodeRole {
    isDarwin = false;
    onepassword = {
      enable = true;
      defaultVault = "Opnix";
    };
    opencode.providers.secret-provider = {
      name = "Secret Provider";
      onePasswordItem = "Secret Item/credential";
      baseURLOpnixItem = "";
    };
  };
  opencodeSecretsHome =
    (lib.evalModules {
      modules = [
        {
          options.home = {
            username = lib.mkOption {type = lib.types.str;};
            file = lib.mkOption {
              type = lib.types.attrsOf lib.types.anything;
              default = {};
            };
            sessionVariables = lib.mkOption {
              type = lib.types.attrsOf lib.types.str;
              default = {};
            };
          };
          options.programs = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = {};
          };
          config = {
            home.username = "hm-test";
            _module.args = {
              inherit pkgs;
              osConfig = {myConfig = opencodeSecretOsConfig;};
            };
          };
        }
        ../modules/home-manager/opencode.nix
      ];
    }).config;
  opencodeSecretFiles = builtins.attrValues opencodeSecretsHome.programs.onepassword-secrets.secrets;
  opencodeSecret = lib.findFirst (secret: secret.path == ".config/opencode/secrets/secret-provider-apikey") null opencodeSecretFiles;

  # --- shell aliases test ---
  # Import aliases.nix as a home-manager module to check it defines shellAliases
  # Note: aliases.nix reads from config.myConfig which needs the options module
  aliasesEval = lib.evalModules {
    modules =
      stubModules
      ++ [
        {
          # Stub home-manager options that aliases.nix sets
          options.home.shellAliases = lib.mkOption {
            type = lib.types.attrsOf lib.types.str;
            default = {};
          };
          # aliases.nix accesses config.myConfig.onepassword.enable via `or {}`
          # guard — no explicit onepassword stub needed here.
        }
        ../modules/home-manager/aliases.nix
      ];
  };
  inherit (aliasesEval.config.home) shellAliases;

  # Evaluate the shared user module with 1Password SSH agent enabled.
  sshAgentEval =
    (lib.evalModules {
      modules =
        stubModules
        ++ [
          ../modules/roles/agent-skills.nix
          ../modules/common/onepassword.nix
          {
            options.assertions = lib.mkOption {
              type = lib.types.listOf lib.types.anything;
              default = [];
            };
            options.home-manager.users = lib.mkOption {
              type = lib.types.attrsOf lib.types.anything;
              default = {};
            };
          }
          ../modules/common/users.nix
          {
            config.myConfig = {
              onepassword = {
                enableSSHAgent = true;
                useSSHForGitHub = true;
              };
              users = [
                {
                  name = "ssh-test";
                  email = "ssh-test@example.invalid";
                }
              ];
            };
          }
        ];
    }).config;
  sshAgentUser = sshAgentEval.home-manager.users.ssh-test;
  httpsGitEval =
    (lib.evalModules {
      modules =
        stubModules
        ++ [
          ../modules/roles/agent-skills.nix
          ../modules/common/onepassword.nix
          {
            options.assertions = lib.mkOption {
              type = lib.types.listOf lib.types.anything;
              default = [];
            };
            options.home-manager.users = lib.mkOption {
              type = lib.types.attrsOf lib.types.anything;
              default = {};
            };
          }
          ../modules/common/users.nix
          {
            config.myConfig = {
              users = [
                {
                  name = "https-test";
                  email = "https-test@example.invalid";
                }
              ];
            };
          }
        ];
    }).config;
  httpsGitUser = httpsGitEval.home-manager.users.https-test;
  expectedSshAgentSocket =
    if sshAgentEval.myConfig.isDarwin
    then "/Users/ssh-test/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
    else "/home/ssh-test/.1password/agent.sock";
  expectedSshIdentityAgent =
    if sshAgentEval.myConfig.isDarwin
    then ''"~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"''
    else expectedSshAgentSocket;
  canonicalSshPublicKey = import ../library/ssh-public-key.nix;
in {
  # Test opencode option defaults
  opencodeOptionsTest =
    pkgs.runCommand "test-opencode-options"
    {}
    ''
      echo "=== Testing OpenCode Option Defaults ==="

      ${
        if !opencodeDefaults.enable
        then ''echo "  enable default = false: OK"''
        else ''echo "  enable should default to false!"; exit 1''
      }

      ${
        if opencodeDefaults.providers == {}
        then ''echo "  providers default = {}: OK"''
        else ''echo "  providers should default to empty!"; exit 1''
      }

      ${
        if opencodeDefaults.extraMcpServers == {}
        then ''echo "  extraMcpServers default = {}: OK"''
        else ''echo "  extraMcpServers should default to empty!"; exit 1''
      }

      ${
        if opencodeDefaults.model == null
        then ''echo "  model default = null: OK"''
        else ''echo "  model should default to null!"; exit 1''
      }

      ${
        if opencodeDefaults.theme == "system"
        then ''echo "  theme default = system: OK"''
        else ''echo "  theme should default to system!"; exit 1''
      }

      echo "All opencode option defaults verified"
      touch $out
    '';

  # Test opencode custom option values
  opencodeCustomOptionsTest =
    pkgs.runCommand "test-opencode-custom-options"
    {}
    ''
      echo "=== Testing OpenCode Custom Options ==="

      ${
        if opencodeCustom.enable
        then ''echo "  enable = true: OK"''
        else ''echo "  enable should be true!"; exit 1''
      }

      ${
        if opencodeCustom.providers ? custom-provider
        then ''echo "  providers.custom-provider defined: OK"''
        else ''echo "  providers.custom-provider should be defined!"; exit 1''
      }

      ${
        if opencodeCustom.extraMcpServers ? test-server
        then ''echo "  extraMcpServers.test-server defined: OK"''
        else ''echo "  extraMcpServers.test-server should be defined!"; exit 1''
      }

      ${
        if opencodeCustom.model == "claude-3-5-sonnet"
        then ''echo "  model = claude-3-5-sonnet: OK"''
        else ''echo "  model should be claude-3-5-sonnet!"; exit 1''
      }

      ${
        if opencodeCustom.theme == "dark"
        then ''echo "  theme = dark: OK"''
        else ''echo "  theme should be dark!"; exit 1''
      }

      echo "All opencode custom options verified"
      touch $out
    '';

  # Test the role's Bifrost provider uses the Anthropic-compatible API and
  # enables the discovery plugin without removing other providers.
  opencodeBifrostDefaultsTest =
    pkgs.runCommand "test-opencode-bifrost-defaults"
    {}
    ''
      echo "=== Testing OpenCode Bifrost Defaults ==="

      ${
        if opencodeRole.opencode.enable
        then ''echo "  OpenCode role enables OpenCode configuration: OK"''
        else ''echo "  OpenCode role should enable OpenCode configuration!"; exit 1''
      }

      ${
        if opencodeRole.opencode.model == null
        then ''echo "  default model unset for model discovery: OK"''
        else ''echo "  default model should be unset for model discovery!"; exit 1''
      }

      ${
        if opencodeRole.opencode.providers.local-bifrost.package == "@opencode/ai/providers/anthropic-compatible"
        then ''echo "  Bifrost V2 adapter configured: OK"''
        else ''echo "  Bifrost V2 adapter should use @opencode/ai/providers/anthropic-compatible!"; exit 1''
      }

      ${
        if opencodeRole.opencode.providers.local-bifrost.apiKey == "bifrost-local"
        then ''echo "  Bifrost local API key configured: OK"''
        else ''echo "  Bifrost local API key should be configured!"; exit 1''
      }

      ${
        if opencodeRole.opencode.providers.local-bifrost.models ? "omlx/qwen4-35b-a3b"
        then ''echo "  oMLX model explicitly configured: OK"''
        else ''echo "  oMLX model should be explicitly configured!"; exit 1''
      }

      ${
        if opencodeRole.opencode.providers ? local-bifrost
        then ''echo "  Bifrost provider preserved: OK"''
        else ''echo "  Bifrost provider should be configured!"; exit 1''
      }

      ${
        if !(opencodeHome.programs.opencode.settings ? model)
        then ''echo "  generated OpenCode model omitted for discovery: OK"''
        else ''echo "  generated OpenCode model should be omitted for discovery!"; exit 1''
      }

      ${
        if opencodeHome.programs.opencode.settings.providers.local-bifrost.package == "@opencode/ai/providers/anthropic-compatible"
        then ''echo "  generated V2 Anthropic-compatible adapter: OK"''
        else ''echo "  generated V2 Anthropic-compatible adapter is incorrect!"; exit 1''
      }

      ${
        if opencodeHome.programs.opencode.settings.providers.local-bifrost.settings.apiKey == "bifrost-local"
        then ''echo "  generated Bifrost local API key: OK"''
        else ''echo "  generated Bifrost local API key is incorrect!"; exit 1''
      }

      ${
        if opencodeHome.programs.opencode.settings.providers.local-bifrost.settings.baseURL == "http://127.0.0.1:8081/anthropic/v1"
        then ''echo "  generated Bifrost Anthropic API URL = /anthropic/v1: OK"''
        else ''echo "  generated Bifrost API URL should use the Anthropic /anthropic/v1 endpoint!"; exit 1''
      }

      ${
        if opencodeHome.programs.opencode.settings.providers.local-bifrost.settings.modelsDiscovery.endpoint == "/v1/models"
        then ''echo "  generated Bifrost discovery URL = /v1/models: OK"''
        else ''echo "  generated Bifrost discovery URL should be /v1/models!"; exit 1''
      }

      ${
        if opencodeHome.programs.opencode.settings.providers.local-bifrost.settings.modelsDiscovery.modelInfoFormat == "bifrost"
        then ''echo "  generated Bifrost metadata discovery: OK"''
        else ''echo "  generated Bifrost metadata discovery is incorrect!"; exit 1''
      }

      ${
        if builtins.elem "opencode-models-discovery@2.4.2" opencodeHome.programs.opencode.settings.plugins
        then ''echo "  V2 discovery plugin loaded: OK"''
        else ''echo "  V2 discovery plugin should be loaded!"; exit 1''
      }

      ${
        if opencodeHome.programs.opencode.settings.providers.local-bifrost.settings.modelsDiscovery.cache.ttlSeconds == 900
        then ''echo "  discovery cache TTL = 15 minutes: OK"''
        else ''echo "  discovery cache TTL should be 900 seconds!"; exit 1''
      }

      echo "All OpenCode Bifrost defaults verified"
      touch $out
    '';

  opencodeV2BifrostProviderTest = pkgs.runCommand "test-opencode-v2-bifrost-provider" {} ''
    echo "=== Testing OpenCode V2 Bifrost provider ==="
    SETTINGS=${lib.escapeShellArg (builtins.toJSON opencodeV2DynamicProvider)}
    ${pkgs.python3}/bin/python - "$SETTINGS" <<'PY'
    import json
    import sys

    settings = json.loads(sys.argv[1])
    provider = settings["providers"]["megamanx-bifrost"]
    assert provider["package"] == "@opencode/ai/providers/openai-compatible", provider
    assert provider["settings"]["baseURL"] == "http://megamanx:8081/v1", provider
    assert provider["settings"]["apiKey"] == "{file:~/.config/opencode/secrets/megamanx-bifrost-apikey}", provider
    assert provider["settings"]["modelsDiscovery"]["enabled"] is True, provider
    assert provider["settings"]["modelsDiscovery"]["cache"]["ttlSeconds"] == 900, provider
    assert provider["models"]["opencode-go/gpt-6-luna"]["name"] == "GPT-6 Luna", provider
    assert settings["model"] == "megamanx-bifrost/opencode-go/gpt-6-luna", settings
    assert "megamanx-bifrost" not in settings.get("provider", {}), settings
    assert "opencode-models-discovery@2.4.2" in settings["plugins"], settings
    PY
    touch $out
  '';

  # Home Manager API-key files under the user's home must be owned by that user.
  opencodeSecretOwnerTest =
    pkgs.runCommand "test-opencode-secret-owner"
    {}
    ''
      echo "=== Testing OpenCode API-key secret ownership ==="

      ${
        if opencodeSecret != null && opencodeSecret.owner == "hm-test"
        then ''echo "  API-key file owner matches Home Manager user: OK"''
        else ''echo "  API-key file must be owned by the Home Manager user"; exit 1''
      }

      touch $out
    '';

  # Test shell aliases are defined
  shellAliasesTest =
    pkgs.runCommand "test-shell-aliases"
    {}
    ''
      echo "=== Testing Shell Aliases ==="

      # Verify jj aliases exist
      ${
        if shellAliases ? jjn
        then ''echo "  jjn (jj new) alias defined: OK"''
        else ''echo "  jjn alias should be defined!"; exit 1''
      }

      ${
        if shellAliases ? jjl
        then ''echo "  jjl (jj log) alias defined: OK"''
        else ''echo "  jjl alias should be defined!"; exit 1''
      }

      ${
        if shellAliases ? jjd
        then ''echo "  jjd (jj diff) alias defined: OK"''
        else ''echo "  jjd alias should be defined!"; exit 1''
      }

      # Verify opencode alias
      ${
        if shellAliases ? oc
        then ''echo "  oc (opencode) alias defined: OK"''
        else ''echo "  oc alias should be defined!"; exit 1''
      }

      # Verify devenv task aliases
      ${
        if shellAliases ? dtr
        then ''echo "  dtr (devenv tasks run) alias defined: OK"''
        else ''echo "  dtr alias should be defined!"; exit 1''
      }

      ${
        if shellAliases ? dtl
        then ''echo "  dtl (devenv tasks list) alias defined: OK"''
        else ''echo "  dtl alias should be defined!"; exit 1''
      }

      # Verify ops alias (conditional on 1Password)
      ${
        if shellAliases ? ops
        then ''echo "  ops alias defined: OK"''
        else ''echo "  ops alias should be defined!"; exit 1''
      }

      ${
        if !(shellAliases ? agentsudo)
        then ''echo "  agentsudo alias removed: OK"''
        else ''echo "  agentsudo alias should be removed!"; exit 1''
      }

      echo "  Total aliases: ${toString (builtins.length (builtins.attrNames shellAliases))}"
      echo "  Aliases: ${builtins.concatStringsSep ", " (builtins.attrNames shellAliases)}"

      echo "All shell aliases verified"
      touch $out
    '';

  # Test aerospace option defaults
  aerospaceOptionsTest =
    pkgs.runCommand "test-aerospace-options"
    {}
    ''
      echo "=== Testing aerospace Option Defaults ==="

      ${
        if aerospaceDefaults.externalMonitor == null
        then ''echo "  externalMonitor default = null: OK"''
        else ''echo "  externalMonitor should default to null!"; exit 1''
      }

      echo "All aerospace option defaults verified"
      touch $out
    '';

  # Test aerospace custom option values
  aerospaceCustomOptionsTest =
    pkgs.runCommand "test-aerospace-custom-options"
    {}
    ''
      echo "=== Testing aerospace Custom Options ==="

      ${
        if aerospaceCustom.externalMonitor == "TEST"
        then ''echo "  externalMonitor = TEST: OK"''
        else ''echo "  externalMonitor should be TEST!"; exit 1''
      }

      echo "All aerospace custom options verified"
      touch $out
    '';

  # Test opencode provider baseURLOpnixItem option default and custom value
  opencodeProviderOpnixUrlTest = let
    providerOpnixDefaultEval =
      (lib.evalModules {
        modules =
          stubModules
          ++ [
            {
              config.myConfig.opencode = {
                enable = true;
                providers = {
                  test-provider = {
                    name = "Test Provider";
                    baseURL = "https://api.example.com/v1";
                  };
                };
              };
            }
          ];
      }).config.myConfig.opencode.providers;

    providerOpnixCustomEval =
      (lib.evalModules {
        modules =
          stubModules
          ++ [
            {
              config.myConfig.opencode = {
                enable = true;
                providers = {
                  secret-provider = {
                    name = "Secret Provider";
                    baseURLOpnixItem = "op://Vault/LiteLLM/baseURL";
                  };
                };
              };
            }
          ];
      }).config.myConfig.opencode.providers;
  in
    pkgs.runCommand "test-opencode-provider-opnix-url"
    {}
    ''
      echo "=== Testing OpenCode Provider baseURLOpnixItem Options ==="

      ${
        if providerOpnixDefaultEval.test-provider.baseURLOpnixItem == ""
        then ''echo "  baseURLOpnixItem default = empty string: OK"''
        else ''echo "  baseURLOpnixItem should default to empty string!"; exit 1''
      }

      ${
        if providerOpnixDefaultEval.test-provider.baseURL == "https://api.example.com/v1"
        then ''echo "  baseURL can still be set directly: OK"''
        else ''echo "  baseURL should be settable directly!"; exit 1''
      }

      ${
        if providerOpnixCustomEval.secret-provider.baseURLOpnixItem == "op://Vault/LiteLLM/baseURL"
        then ''echo "  baseURLOpnixItem custom value: OK"''
        else ''echo "  baseURLOpnixItem should be op://Vault/LiteLLM/baseURL!"; exit 1''
      }

      ${
        if providerOpnixCustomEval.secret-provider.baseURL == ""
        then ''echo "  baseURL defaults to empty when using opnix: OK"''
        else ''echo "  baseURL should default to empty string!"; exit 1''
      }

      echo "All opencode provider opnix URL option tests verified"
      touch $out
    '';

  # Verify the jj workspace access plugin is installed in OpenCode's global
  # plugin directory when OpenCode is enabled.
  onepasswordSshAgentConfigTest =
    pkgs.runCommand "test-onepassword-ssh-agent-config"
    {}
    ''
      echo "=== Testing 1Password SSH Agent Configuration ==="

      ${
        if sshAgentUser.home.sessionVariables.SSH_AUTH_SOCK == expectedSshAgentSocket
        then ''echo "  SSH_AUTH_SOCK points to the platform agent socket: OK"''
        else ''echo "  SSH_AUTH_SOCK does not point to the platform agent socket!"; exit 1''
      }

      ${
        if sshAgentUser.programs.ssh.settings."*".IdentityAgent == expectedSshIdentityAgent
        then ''echo "  OpenSSH uses the platform agent socket: OK"''
        else ''echo "  OpenSSH does not use the platform agent socket!"; exit 1''
      }

      touch $out
    '';

  sshGitHubConfigTest =
    pkgs.runCommand "test-ssh-github-config"
    {}
    ''
      echo "=== Testing SSH configuration for GitHub tools ==="

      ${
        if sshAgentUser.programs.git.settings.user.signingkey == canonicalSshPublicKey
        then ''echo "  Git uses the canonical public key: OK"''
        else ''echo "  Git does not use the canonical public key!"; exit 1''
      }

      ${
        if
          sshAgentUser.programs.git.settings.gpg.format
          == "ssh"
          && sshAgentUser.programs.git.settings.commit.gpgsign
        then ''echo "  Git and Jujutsu commit signing use SSH: OK"''
        else ''echo "  Git and Jujutsu SSH commit signing is incomplete!"; exit 1''
      }

      ${
        if sshAgentUser.programs.git.settings.url."git@github.com:".insteadOf == ["https://github.com/"]
        then ''echo "  GitHub Git URLs use SSH: OK"''
        else ''echo "  GitHub Git URLs do not use SSH!"; exit 1''
      }

      ${
        if sshAgentUser.programs.gh.settings.git_protocol == "ssh"
        then ''echo "  GitHub CLI uses SSH with explicit transport opt-in: OK"''
        else ''echo "  GitHub CLI should use SSH with explicit transport opt-in!"; exit 1''
      }

      ${
        if httpsGitEval.myConfig.onepassword.enableSSHAgent
        then ''echo "  Default 1Password SSH agent remains enabled: OK"''
        else ''echo "  The default SSH-agent test scenario is no longer exercising an enabled agent!"; exit 1''
      }

      ${
        if httpsGitUser.programs.gh.settings.git_protocol == "https"
        then ''echo "  GitHub CLI defaults to HTTPS without explicit SSH transport opt-in: OK"''
        else ''echo "  GitHub CLI should default to HTTPS without explicit SSH transport opt-in!"; exit 1''
      }

      ${
        if !((httpsGitUser.programs.git.settings.url or {}) ? "git@github.com:")
        then ''echo "  Git URLs are not rewritten to SSH without explicit transport opt-in: OK"''
        else ''echo "  Git URLs must not be rewritten to SSH without explicit transport opt-in!"; exit 1''
      }

      ${
        if sshAgentUser.xdg.configFile."gh/config.yml".force
        then ''echo "  Existing GitHub CLI config can be replaced: OK"''
        else ''echo "  Existing GitHub CLI config would block activation!"; exit 1''
      }

      touch $out
    '';
}
