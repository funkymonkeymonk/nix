{
  pkgs,
  inputs,
  ...
}: let
  devenvPkgs = pkgs.extend (import ./overlays {inherit inputs;});
  devenvPackages = import ./modules/roles/devenv-packages.nix {pkgs = devenvPkgs;};
  developerPackages = import ./modules/roles/developer-packages.nix {pkgs = devenvPkgs;};

  grafanaSkillPaths = [
    "grafana-core/dashboarding"
    "grafana-core/promql"
    "grafana-core/grafana-oss"
    "grafana-core/alerting-irm"
    "grafana-core/alloy"
    "grafana-core/beyla"
    "grafana-core/opentelemetry"
    "grafana-core/skill-authoring"
    "grafana-lgtm/loki"
    "grafana-lgtm/prometheus"
    "grafana-datasources/datasources-provisioning"
  ];
  grafanaSkillVendor = pkgs.runCommand "grafana-agent-skills" {} (
    ''      mkdir -p $out/.agents/skills
    ''
    + pkgs.lib.concatMapStringsSep "\n" (skillPath: let
      skillName = builtins.baseNameOf skillPath;
    in ''cp -R ${inputs.grafana-skills}/skills/${skillPath} $out/.agents/skills/${skillName}'')
    grafanaSkillPaths
  );
  grafanaSkillFiles = pkgs.lib.listToAttrs (map (skillPath: let
      skillName = builtins.baseNameOf skillPath;
    in {
      name = ".agents/skills/${skillName}";
      value.source = "${grafanaSkillVendor}/.agents/skills/${skillName}";
    })
    grafanaSkillPaths);
  runWithSudoPassword = ''
    resolve_machine_config_name() {
      local config_set="$1"
      local hostname="$2"

      if [[ "$config_set" != "darwinConfigurations" ]]; then
        printf '%s' "$hostname"
        return 0
      fi

      local configs cfg primary_user
      configs=$(nix eval --impure --json "path:.#''${config_set}" --apply 'builtins.attrNames' 2>/dev/null | jq -r '.[]') || return 1

      for cfg in $configs; do
        if [[ "$cfg" == "$hostname" ]]; then
          printf '%s' "$cfg"
          return 0
        fi
      done

      for cfg in $configs; do
        primary_user=$(nix eval --impure --raw "path:.#darwinConfigurations.$cfg.config.system.primaryUser" 2>/dev/null || true)
        if [[ -n "$primary_user" && "$hostname" == *"$primary_user"* ]]; then
          printf '%s' "$cfg"
          return 0
        fi
      done

      echo "ERROR: No Darwin configuration found for host: $hostname (available: $configs)" >&2
      return 1
    }

    resolve_sudo_password_ref() {
      local reference="$1"
      local default_vault="$2"

      if [[ "$reference" == op://* ]]; then
        printf '%s' "$reference"
      else
        printf 'op://%s/%s' "$default_vault" "$reference"
      fi
    }

    get_sudo_password_path() {
      local config_set="$1"
      local config_name="$2"
      local hostname="$3"
      local custom_ref default_vault

      custom_ref=$(nix eval --impure --raw "path:.#''${config_set}.''${config_name}.config.myConfig.onepassword.sudoPasswordRef" 2>/dev/null || true)
      default_vault=$(nix eval --impure --raw "path:.#''${config_set}.''${config_name}.config.myConfig.onepassword.defaultVault" 2>/dev/null || echo "Opnix")
      if [[ -z "$custom_ref" ]]; then
        custom_ref="''${hostname} Sudo Password/password"
      fi

      resolve_sudo_password_ref "$custom_ref" "$default_vault"
    }

    run_with_sudo_password() {
      local password_path="$1"
      shift

      if ! command -v op &> /dev/null; then
        echo "ERROR: 1Password CLI (op) not found"
        echo "Install 1Password CLI to use this task"
        return 1
      fi

      local sudo_password
      echo "Fetching sudo password from 1Password..."
      echo "  Path: $password_path"
      sudo_password=$(op read "$password_path" 2>&1) || {
        echo "ERROR: Failed to read sudo password from 1Password"
        echo "  Attempted path: $password_path"
        return 1
      }

      printf '%s\n' "$sudo_password" | sudo -S "$@"
    }
  '';
  ciCheckPlanExec = {
    group,
    description,
  }: {
    inherit description;
    input = {
      batchSize = 3;
      checkPrefixes = ["*"];
    };
    exec = "bash ./.github/scripts/ci-checks.sh plan ${group}";
  };
  ciCheckBuildExec = {
    group,
    description,
    useInputChecks ? false,
  }: {
    inherit description;
    input = {maxJobs = 2;} // devenvPkgs.lib.optionalAttrs useInputChecks {checks = [];};
    exec = "bash ./.github/scripts/ci-checks.sh build ${group}";
  };
  ciChecksTask = {
    group,
    description,
  }:
    ciCheckBuildExec {inherit group description;};
  machinesTask = operation: withPlanId: {
    description = "Run the explicitly named ${operation} machine operation";
    input =
      {machine = "";}
      // (
        if withPlanId
        then {planId = "";}
        else {}
      )
      // (
        if operation == "deploy"
        then {
          useMachinesAsBuilders = false;
          yes = false;
        }
        else {}
      );
    exec = ''
      set -euo pipefail
      task_input=''${DEVENV_TASK_INPUT:-'{}'}
      machine=$(jq -er '.machine | select(type == "string" and length > 0)' <<< "$task_input") || {
        echo "Pass an explicit target with --input machine=<name>" >&2
        exit 64
      }
      ${
        if withPlanId
        then ''
          plan_id=$(jq -er '.planId | select(type == "string" and length > 0)' <<< "$task_input") || {
            echo "Pass an explicit reviewed plan ID with --input planId=<id>" >&2
            exit 64
          }
          exec ./scripts/machine-ops.sh ${operation} "$machine" "$plan_id"
        ''
        else if operation == "deploy"
        then ''
          use_machines_as_builders=$(jq -r '(.useMachinesAsBuilders // false) | tostring' <<< "$task_input")
          yes=$(jq -r '(.yes // false) | tostring' <<< "$task_input")
          case "$use_machines_as_builders:$yes" in
            true:true) exec ./scripts/machine-ops.sh deploy "$machine" --use-machines-as-builders --yes ;;
            true:false) exec ./scripts/machine-ops.sh deploy "$machine" --use-machines-as-builders ;;
            false:true) exec ./scripts/machine-ops.sh deploy "$machine" --yes ;;
            false:false) exec ./scripts/machine-ops.sh deploy "$machine" ;;
            *) echo "useMachinesAsBuilders and yes must be true or false" >&2; exit 64 ;;
          esac
        ''
        else ''
          exec ./scripts/machine-ops.sh ${operation} "$machine"
        ''
      }
    '';
  };
in {
  imports =
    [
      (import ./library/machines/devenv.nix {inherit inputs;})
    ]
    ++ (
      if builtins.pathExists ./devenv.local.nix
      then [./devenv.local.nix]
      else []
    );

  packages =
    devenvPackages
    ++ developerPackages
    ++ [
      # Nix tooling specific to developing this repository
      pkgs.eza
      pkgs.alejandra
      pkgs.statix
      pkgs.deadnix
      pkgs.nix-tree
      pkgs.nvd
      pkgs.nixd

      # Devenv-specific additions for working on this repo
      pkgs.optnix
      pkgs.nix-unit

      # Linting and formatting
      pkgs.yamllint
      pkgs.yamlfmt
      pkgs.shellcheck

      # CI and deployment
      pkgs.cachix
      pkgs.deploy-rs

      # Utility
      pkgs.rsync
      pkgs.sshpass
    ];

  files = grafanaSkillFiles;

  # Shell aliases for devenv tasks
  enterShell = ''
    # devenv task runner aliases
    alias dt="devenv tasks run"
    alias dtr="devenv tasks run"
    alias dtl="devenv tasks list"

    # devenv requires namespaced task names, but keep the documented short
    # command working for users already inside the devenv shell.
    devenv() {
      if [[ "''${1:-}" == "tasks" && "''${2:-}" == "run" && "''${3:-}" == "switch" ]]; then
        shift 3
        command devenv tasks run system:switch "$@"
      else
        command devenv "$@"
      fi
    }

    # ============================================
    # JJ Workspace Support - Check if in workspace
    # ============================================
    # Source shared workspace detection library
    source ./modules/common/scripts/jj-workspace-lib

    # Check if we're in a jj workspace
    if command -v jj &>/dev/null; then
      _JJ_WORKSPACE_ROOT=$(jj root 2>/dev/null || pwd)
      _JJ_REPO_ROOT=$(detect_jj_repo_root "$_JJ_WORKSPACE_ROOT" || echo "$_JJ_WORKSPACE_ROOT")
      export JJ_WORKSPACE_ROOT="''${JJ_WORKSPACE_ROOT-$_JJ_WORKSPACE_ROOT}"
      export JJ_REPO_ROOT="''${JJ_REPO_ROOT-$_JJ_REPO_ROOT}"

      if is_jj_workspace "$_JJ_WORKSPACE_ROOT" "$_JJ_REPO_ROOT"; then
        # In workspace - create functions that run from repo root
        echo "📁 JJ Workspace: $(basename "$_JJ_WORKSPACE_ROOT")"
        echo "   Switch will run from: $_JJ_REPO_ROOT"
        echo ""

        # Use functions instead of aliases for better compatibility
        s() { (cd "$JJ_REPO_ROOT" && devenv tasks run system:switch "$@"); }
        switch() { (cd "$JJ_REPO_ROOT" && devenv tasks run system:switch "$@"); }
      else
        # In main repo - use normal functions
        s() { devenv tasks run system:switch "$@"; }
        switch() { devenv tasks run system:switch "$@"; }
      fi
    else
      # No jj - use normal functions
      s() { devenv tasks run system:switch "$@"; }
      switch() { devenv tasks run system:switch "$@"; }
    fi

    # Cleanup temp variables
    unset _JJ_WORKSPACE_ROOT _JJ_REPO_ROOT 2>/dev/null || true

    # Source interactive TUI functions (use these instead of devenv tasks)
    source ./modules/common/scripts/dev-ide
    source ./modules/common/scripts/pr-review
  '';

  scripts.machine-new = {
    exec = ''exec "$DEVENV_ROOT/scripts/machine-scaffold.sh" "$@"'';
    description = "Interactively scaffold a machine target without applying it";
  };

  scripts.nix-gc.exec = ''
    set -euo pipefail
    ${runWithSudoPassword}

    case "$(uname -s)" in
      Darwin)
        PLATFORM="macOS"
        ;;
      Linux)
        PLATFORM="NixOS/Linux"
        ;;
      *)
        echo "This script only supports macOS and NixOS/Linux"
        exit 1
        ;;
    esac

    KEEP_DAYS="''${KEEP_DAYS:-30}"
    if [[ ! "$KEEP_DAYS" =~ ^[1-9][0-9]*$ ]]; then
      echo "KEEP_DAYS must be a positive number of days (default: 30)"
      exit 1
    fi

    echo "Platform: $PLATFORM"
    echo "Removing unused Nix store paths and generations older than $KEEP_DAYS days"
    echo "Run with KEEP_DAYS=7 for a more aggressive cleanup."

    HOSTNAME=$(hostname -s)
    if [[ "$PLATFORM" == "macOS" ]]; then
      CONFIG_SET="darwinConfigurations"
    else
      CONFIG_SET="nixosConfigurations"
    fi
    CONFIG_NAME=$(resolve_machine_config_name "$CONFIG_SET" "$HOSTNAME") || exit 1
    PASSWORD_PATH=$(get_sudo_password_path "$CONFIG_SET" "$CONFIG_NAME" "$HOSTNAME")
    run_with_sudo_password "$PASSWORD_PATH" \
      nix-collect-garbage --delete-older-than "''${KEEP_DAYS}d"
  '';

  # Disable devenv's built-in cachix module — we manage cachix manually via pkgs.cachix.
  # The module's default `cachix.package` evaluation can fail in CI when the devenv binary
  # version doesn't match the project's nixpkgs pin (e.g., different Nix store closures).
  # CI pins devenv to flake.lock's nixpkgs rev to prevent this mismatch.
  cachix.enable = false;

  # https://devenv.sh/git-hooks/
  git-hooks = {
    hooks = {
      alejandra = {
        enable = true;
        stages = ["pre-commit" "pre-push"];
      };
      statix = {
        enable = true;
        # Existing repository findings are advisory; keep switch hooks aligned
        # with check:lint, which already treats statix warnings as non-blocking.
        entry = "${pkgs.bash}/bin/bash -c '${pkgs.statix}/bin/statix check . || true'";
        pass_filenames = false;
        stages = ["pre-commit" "pre-push"];
      };
      deadnix = {
        enable = true;
        entry = "${pkgs.deadnix}/bin/deadnix --no-underscore";
        stages = ["pre-commit" "pre-push"];
      };
      yamllint = {
        enable = true;
        stages = ["pre-commit" "pre-push"];
      };

      # Quick syntax check for pre-commit (fast - < 2 seconds)
      quick-nix-check = {
        enable = true;
        name = "quick-nix-syntax";
        entry = ''
          ${pkgs.bash}/bin/bash -c '
            for file in "$@"; do
              if ! ${pkgs.nix}/bin/nix-instantiate --parse "$file" > /dev/null 2>&1; then
                echo "❌ Syntax error in: $file"
                exit 1
              fi
            done
            echo "✓ Nix syntax OK"
          ' bash
        '';
        types = ["file"];
        files = "\\.nix$";
        stages = ["pre-commit"];
      };

      # Full flake evaluation check for pre-push (~20 seconds)
      flake-check = {
        enable = true;
        name = "flake-check-no-build";
        entry = ''
          ${pkgs.bash}/bin/bash -c '
            echo "→ Running nix flake check --no-build (this takes ~20s)..."
            if ${pkgs.nix}/bin/nix flake check --no-build --all-systems 2>&1; then
              echo "✓ Flake check passed"
            else
              echo ""
              echo "❌ Flake check failed!"
              echo ""
              echo "Common fixes:"
              echo "  - Run: nix flake check --no-build --all-systems to see full error"
              echo "  - Check for invalid NixOS/home-manager options"
              echo "  - Verify all module imports are correct"
              exit 1
            fi
          '
        '';
        types = ["file"];
        files = "\\.nix$";
        pass_filenames = false;
        stages = ["pre-push"];
      };

      # Cross-platform configuration evaluation check for pre-push
      # Catches module errors, missing options, and platform mismatches before CI
      config-eval-check = {
        enable = true;
        name = "config-eval-check";
        entry = ''
          ${pkgs.bash}/bin/bash -c '
            echo "→ Evaluating all configurations (catches module errors before CI)..."
            FAILED=0
            SKIPPED=0

            # Eval Darwin configs (only on macOS — Linux cannot evaluate Darwin derivations)
            if [[ "$(uname)" == "Darwin" ]]; then
              DARWIN_CONFIGS=$(${pkgs.nix}/bin/nix eval --json .#darwinConfigurations --apply "builtins.attrNames" 2>/dev/null || echo "[]")
              for cfg in $(echo "$DARWIN_CONFIGS" | ${pkgs.jq}/bin/jq -r ".[]"); do
                if ${pkgs.nix}/bin/nix eval --impure --expr "
                  let flake = builtins.getFlake (toString ./.);
                  in flake.darwinConfigurations.\"$cfg\".config.system.build.toplevel != null
                " 2>/dev/null | grep -q "true"; then
                  echo "  ✓ Darwin: $cfg"
                else
                  echo "  ✗ Darwin: $cfg FAILED"
                  FAILED=$((FAILED + 1))
                fi
              done
            else
              echo "  ⊘ Darwin configs: skipped (not on macOS)"
            fi

            # Eval NixOS configs (works cross-platform via nix eval --impure)
            NIXOS_CONFIGS=$(${pkgs.nix}/bin/nix eval --json .#nixosConfigurations --apply "builtins.attrNames" 2>/dev/null || echo "[]")
            for cfg in $(echo "$NIXOS_CONFIGS" | ${pkgs.jq}/bin/jq -r ".[]"); do
              if ${pkgs.nix}/bin/nix eval --impure --expr "
                let flake = builtins.getFlake (toString ./.);
                in flake.nixosConfigurations.\"$cfg\".config.system.build.toplevel != null
              " 2>/dev/null | grep -q "true"; then
                echo "  ✓ NixOS: $cfg"
              else
                # Soft-fail for configs that need /etc/nixos/facter.json
                case "$cfg" in
                  type-*|installer-*|bootstrap)
                    echo "  ⊘ NixOS: $cfg skipped (requires facter.json or special environment)"
                    SKIPPED=$((SKIPPED + 1))
                    ;;
                  *)
                    echo "  ✗ NixOS: $cfg FAILED"
                    FAILED=$((FAILED + 1))
                    ;;
                esac
              fi
            done

            if [ $SKIPPED -gt 0 ]; then
              echo ""
              echo "  $SKIPPED config(s) skipped (need facter.json — tested in CI)"
            fi

            if [ $FAILED -gt 0 ]; then
              echo ""
              echo "✗ $FAILED configuration(s) failed evaluation"
              exit 1
            fi
            echo "✓ All configuration evaluations passed"
          '
        '';
        types = ["file"];
        files = "\\.nix$";
        pass_filenames = false;
        stages = ["pre-push"];
      };

      # Pre-push hook for documentation updates
      docs-update = {
        enable = true;
        name = "docs-update";
        entry = "${./scripts/docs-update.sh}";
        types = ["file"];
        files = "(\\.nix|\\.md)$";
        pass_filenames = false;
        stages = ["pre-push"];
      };
    };
  };

  # All tasks migrated from Taskfile.yml
  tasks = {
    "machines:info" = {
      description = "List declared machines and their build/deployment metadata";
      exec = ''
        exec ./scripts/machine-ops.sh info
      '';
    };
    "machines:chart" = {
      description = "Render a package and component tree for one machine or all machines";
      input = {machine = "";};
      exec = "bash scripts/machine-chart.sh";
    };
    "machines:facts" = machinesTask "facts" false;
    "secrets:create-bifrost-vk" = {
      description = "Generate and store a named Bifrost virtual key in MegamanX's default 1Password vault";
      input = {
        keyName = "";
        confirm = false;
      };
      exec = ''
        set -euo pipefail
        task_input=''${DEVENV_TASK_INPUT:-'{}'}
        if ! jq -e '.confirm == true' <<< "$task_input" >/dev/null; then
          echo "Pass --input confirm=true to create the Bifrost virtual key in 1Password" >&2
          exit 64
        fi
        if ! key_name_with_sentinel=$(jq -erj 'if (.keyName | type) == "string" then .keyName + "__BIFROST_KEY_NAME_END__" else error("keyName must be a string") end' <<< "$task_input"); then
          echo "Pass --input keyName=<name> to identify the Bifrost virtual key" >&2
          exit 64
        fi
        key_name=''${key_name_with_sentinel%__BIFROST_KEY_NAME_END__}
        [[ -n "''${key_name//[[:space:]]/}" && ! "$key_name" =~ [[:cntrl:]] ]] || {
          echo "Bifrost keyName must be non-empty and contain no control characters" >&2
          exit 64
        }
        export OPENSSL_BIN="${pkgs.openssl}/bin/openssl"
        exec bash scripts/create-bifrost-vk.sh --key-name "$key_name" --confirm
      '';
    };
    "secrets:create-bifrost-zero-vk" = {
      description = "Compatibility alias for creating the Zero Bifrost virtual key";
      input = {confirm = false;};
      exec = ''
        set -euo pipefail
        task_input=''${DEVENV_TASK_INPUT:-'{}'}
        if ! jq -e '.confirm == true' <<< "$task_input" >/dev/null; then
          echo "Pass --input confirm=true to create the Bifrost Zero API key in 1Password" >&2
          exit 64
        fi
        export OPENSSL_BIN="${pkgs.openssl}/bin/openssl"
        exec bash scripts/create-bifrost-vk.sh --key-name Zero --confirm
      '';
    };
    "secrets:create-bifrost-setup-token" = {
      description = "Generate and store the Bifrost setup token in MegamanX's default 1Password vault";
      input = {confirm = false;};
      exec = ''
        set -euo pipefail
        task_input=''${DEVENV_TASK_INPUT:-'{}'}
        if ! jq -e '.confirm == true' <<< "$task_input" >/dev/null; then
          echo "Pass --input confirm=true to create the Bifrost setup token in 1Password" >&2
          exit 64
        fi
        export OPENSSL_BIN="${pkgs.openssl}/bin/openssl"
        exec bash scripts/create-bifrost-setup-token.sh --confirm
      '';
    };
    "machines:build" = machinesTask "build" false;
    "machines:check" = machinesTask "check" false;
    "machines:plan" = machinesTask "plan" false;
    "machines:apply" = machinesTask "apply" true;
    "machines:deploy" = machinesTask "deploy" false;
    "machines:deploy-auto" = machinesTask "deploy-auto" false;
    "machines:install" = machinesTask "install" false;

    # ============================================
    # DOCUMENTATION TASKS
    # ============================================

    "docs:all" = {
      description = "Run all documentation tasks (update + validate + generate)";
      after = ["docs:update" "docs:validate" "docs:generate" "docs:generate-options"];
      exec = "echo '✓ All documentation tasks complete'";
    };

    "docs:update" = {
      description = "Update and validate documentation (Diataxis)";
      after = ["docs:generate-options"];
      exec = ''
        ./scripts/docs-update.sh
      '';
    };

    "docs:validate" = {
      description = "Validate documentation structure only";
      exec = ''
        ./scripts/docs-update.sh --validate-only
      '';
    };

    "docs:generate" = {
      description = "Generate reference documentation only";
      after = ["docs:generate-options"];
      exec = ''
        ./scripts/docs-update.sh --generate-only
      '';
    };

    "docs:generate-options" = {
      description = "Generate docs/reference/options.md from the loaded myConfig.* option tree";
      exec = ''
        set -euo pipefail
        nix eval .#lib.optionsDoc.markdown --raw > docs/reference/options.md
        echo "✓ Generated docs/reference/options.md"
      '';
    };

    # ============================================
    # SYSTEM CONFIGURATION TASKS
    # ============================================

    "system:switch" = {
      description = "Apply configuration to current system (platform-aware)";
      exec = ''
        set -euo pipefail
        source ./modules/common/scripts/jj-workspace-lib
        FLAKE_REF=$(resolve_jj_flake_ref)
        ${runWithSudoPassword}

        echo "=== System Switch ==="
        echo ""

        # Detect platform
        if [[ "$(uname)" == "Darwin" ]]; then
          PLATFORM="Darwin"
        else
          PLATFORM="Linux"
        fi
        echo "Platform: $PLATFORM"

        # Get hostname and map to configuration name
        HOSTNAME=$(hostname -s)
        echo "Hostname: $HOSTNAME"

        if [[ "$PLATFORM" == "Darwin" ]]; then
          CONFIG_SET="darwinConfigurations"
        else
          CONFIG_SET="nixosConfigurations"
        fi
        CONFIG_NAME=$(resolve_machine_config_name "$CONFIG_SET" "$HOSTNAME") || exit 1
        echo "Configuration: $CONFIG_NAME"
        echo ""

        PASSWORD_PATH=$(get_sudo_password_path "$CONFIG_SET" "$CONFIG_NAME" "$HOSTNAME")

        if [[ "$PLATFORM" == "Darwin" ]]; then
          # Build and switch with output logging
          SWITCH_LOG="/tmp/system-switch-$(date +%Y%m%d-%H%M%S).log"
          echo "Build log: $SWITCH_LOG"
          echo ""

          set -o pipefail
          run_with_sudo_password "$PASSWORD_PATH" \
            env NIXPKGS_ALLOW_UNFREE=1 darwin-rebuild switch \
            --flake "$FLAKE_REF#$CONFIG_NAME" \
            --impure \
            --show-trace 2>&1 | tee "$SWITCH_LOG" || {
            EXIT_CODE=$?
            echo ""
            echo "ERROR: darwin-rebuild failed with exit code $EXIT_CODE"
            echo ""
            echo "Common issues to check:"
            echo "  - Nix evaluation errors (check --show-trace output above)"
            echo "  - Package build failures"
            echo "  - Permission issues"
            echo "  - Network connectivity for fetching packages"
            exit $EXIT_CODE
          }

        else
          # Linux/NixOS
          # devenv tasks do not guarantee an interactive terminal, so provide
          # sudo with the configured password just as the Darwin path does.
          echo "--- Building Configuration ---"
          echo "Running: nixos-rebuild switch --flake $FLAKE_REF#$CONFIG_NAME"
          echo ""

          run_with_sudo_password "$PASSWORD_PATH" \
            nixos-rebuild switch \
            --flake "$FLAKE_REF#$CONFIG_NAME" \
            --impure \
            --show-trace 2>&1 || {
            EXIT_CODE=$?
            echo ""
            echo "ERROR: nixos-rebuild failed with exit code $EXIT_CODE"
            echo ""
            echo "Common issues to check:"
            echo "  - Nix evaluation errors (check --show-trace output above)"
            echo "  - Package build failures"
            echo "  - Permission issues"
            echo "  - Network connectivity for fetching packages"
            exit $EXIT_CODE
          }
        fi

        echo ""
        echo "=== System Switch Complete ==="
        echo "Configuration '$CONFIG_NAME' applied successfully"
      '';
    };

    "system:gc" = {
      description = "Remove unused Nix store paths and old generations (macOS and NixOS)";
      exec = "nix-gc";
    };

    "system:init" = {
      description = "Initial setup commands (Darwin only)";
      exec = ''
        if [[ "$(uname)" != "Darwin" ]]; then
          echo "This task only runs on macOS"
          exit 1
        fi
        sudo nix run nix-darwin/master#darwin-rebuild -- switch --flake ./
      '';
    };

    # ============================================
    # VALIDATION TASKS
    # ============================================

    "maintenance:refresh-fixed-output-hashes" = {
      description = "Refresh fixed-output hashes for imported flake packages";
      exec = ''
        ./scripts/refresh-fixed-output-hashes.sh
      '';
    };

    "validate:all" = {
      description = "Run all validation tasks (disko + install-script)";
      after = ["validate:disko" "validate:install-script"];
      exec = "echo '✓ All validation tasks complete'";
    };

    "validate:disko" = {
      description = "Validate disko disk configurations";
      exec = ''
        echo "Validating Disko configurations"
        echo "================================="

        for config in single-disk-ext4; do
          echo "Checking disk-configs/$config.nix..."
          # Use nix build --dry-run to validate disko config without triggering
          # type-system recursion that can cause stack overflow with newer nixpkgs
          if nix build .#nixosConfigurations.zero.config.system.build.diskoScript \
              --no-link --dry-run --quiet 2>/dev/null; then
            echo "  disk-configs/$config.nix: valid"
          else
            echo "  disk-configs/$config.nix: INVALID"
            echo ""
            echo "Running build with verbose output:"
            nix build .#nixosConfigurations.zero.config.system.build.diskoScript \
              --no-link --dry-run --show-trace
            exit 1
          fi
        done

        echo ""
        echo "All Disko configurations valid"
      '';
    };

    "validate:install-script" = {
      description = "Validate install-machine.sh script";
      exec = ''
        echo "Validating install-machine.sh"
        echo "================================="

        if [[ ! -f "scripts/install-machine.sh" ]]; then
          echo "ERROR: scripts/install-machine.sh not found"
          exit 1
        fi

        echo "Checking script syntax..."
        if bash -n scripts/install-machine.sh; then
          echo "  Syntax: OK"
        else
          echo "  Syntax: FAILED"
          exit 1
        fi

        echo "Checking script is executable..."
        if [[ -x "scripts/install-machine.sh" ]]; then
          echo "  Executable: OK"
        else
          echo "  Executable: NO (chmod +x may be needed)"
        fi

        echo ""
        echo "Installation script validation complete"
      '';
    };

    # ============================================
    # MAINTENANCE TASKS
    # ============================================

    "flake:update" = {
      description = "Update flake inputs, sync devenv, and refresh fixed-output dependency hashes";
      exec = ''
        set -euo pipefail
        nix flake update
        ./scripts/sync-devenv-inputs.sh
        devenv update
        ./scripts/refresh-fixed-output-hashes.sh
      '';
    };

    # ============================================
    # AGENT SKILLS
    # ============================================
    # Skills come from the pinned personal-skills input; update it with:
    # nix flake update personal-skills

    # ============================================
    # CHECK TASKS (fast, no derivation builds)
    # ============================================

    "check:all" = {
      description = "Run all fast checks (lint + unit tests + eval)";
      after = ["check:lint" "check:unit" "test:eval"];
      exec = "echo '✓ All checks passed'";
    };

    "check:lint" = {
      description = "Run lint checks (formatting + static analysis)";
      exec = "bash .github/scripts/lint.sh";
    };

    "check:overlay-upstreams" = {
      description = "Check reachability of repo-managed overlay source URLs without building packages";
      exec = "bash scripts/check-overlay-upstream-urls.sh";
    };

    "check:unit" = {
      description = "Run nix-unit eval tests (fast, no derivation builds)";
      after = ["test:eval"];
      exec = ''
        echo "=== Running nix-unit tests ==="
        nix-unit ./tests/nix-unit-tests.nix
      '';
    };

    "check:coverage" = {
      description = "Run module test coverage regression guard (fast)";
      exec = ''
        echo "=== Running module coverage regression guard ==="
        CURRENT_SYSTEM=$(nix eval --impure --expr 'builtins.currentSystem' --raw)
        nix build ".#checks.''${CURRENT_SYSTEM}.module-coverage" --no-link --quiet
      '';
    };

    # ============================================
    # CI CHECK GROUPS
    # ============================================

    "ci:checks:pr-plan" = ciCheckPlanExec {
      group = "pr";
      description = "Create a three-check matrix for the legacy pull request check group";
    };
    "ci:checks:changed-plan" = ciCheckPlanExec {
      group = "non-vm";
      description = "Create a matrix for non-VM checks affected by changed files";
    };
    "ci:checks:pr-shard" = ciCheckBuildExec {
      group = "pr";
      description = "Build one pull request check shard with conservative runner parallelism";
      useInputChecks = true;
    };
    "ci:checks:changed-shard" = ciCheckBuildExec {
      group = "non-vm";
      description = "Build one changed non-VM pull request check shard";
      useInputChecks = true;
    };
    "ci:checks:pr" = ciChecksTask {
      group = "pr";
      description = "Build core non-VM checks for pull requests";
    };
    "ci:checks:extended" = ciChecksTask {
      group = "extended";
      description = "Build deferred package, Bifrost, and Nix unit checks on trusted scheduled runs";
    };
    "ci:checks:vm-pr" = ciChecksTask {
      group = "vm-pr";
      description = "Build core NixOS VM smoke checks for pull requests";
    };
    "ci:checks:vm-extended" = ciChecksTask {
      group = "vm-extended";
      description = "Build full role-package VM checks on trusted scheduled runs";
    };

    # ============================================
    # TEST TASKS (eval gates build)
    # ============================================

    "ci:checks:non-vm" = ciChecksTask {
      group = "non-vm";
      description = "Build all non-VM CI checks in one invocation with at most two concurrent jobs";
    };

    "ci:checks:vm" = ciChecksTask {
      group = "vm";
      description = "Build the NixOS VM CI checks with at most two concurrent jobs";
    };

    "test:all" = {
      description = "Run all tests (eval + module tests)";
      after = ["test:eval" "test:build-checks" "test:machine-chart"];
      exec = ''
        echo "=== Final Results ==="
        echo "All tests passed"
      '';
    };

    "test:machines-e2e" = {
      description = "Run the host-based disposable NixOS QEMU and Machines integration test";
      exec = "bash tests/test-machines-e2e.sh";
    };

    "test:machine-chart" = {
      description = "Test reusable machine chart generation and package grouping";
      exec = "bash tests/test-machine-chart.sh";
    };

    "test:eval" = {
      description = "Evaluate all NixOS and Darwin configurations (gates builds)";
      exec = ''
        set -euo pipefail

        # Skip in CI when configs were already evaluated by discover-targets job
        if [[ "''${SKIP_CONFIG_EVAL:-}" == "true" ]]; then
          echo "SKIP_CONFIG_EVAL=true — skipping config evaluation (already validated in CI discover step)"
          exit 0
        fi

        echo "=== Configuration Evaluation ==="
        echo ""
        bash tests/test-platform-deprecation-warnings.sh
        CURRENT_HOST=$(hostname -s)
        export CURRENT_HOST

        HAS_FACTER=false
        if [ -f /etc/nixos/facter.json ]; then
          HAS_FACTER=true
        elif sudo -n mkdir -p /etc/nixos 2>/dev/null; then
          sudo tee /etc/nixos/facter.json > /dev/null << 'EOF'
        {
          "version": 1,
          "hardware": {
            "cpu": {"vendor": "GenuineIntel", "brand": "Intel"},
            "memory": {"size": 16384}
          },
          "networking": {
            "defaultGateway": {"interface": "eth0"}
          }
        }
        EOF
          HAS_FACTER=true
        fi

        echo "Evaluating NixOS configurations..."
        NIXOS_RESULTS=$(nix eval --impure --json --expr '
          let
             flake = builtins.getFlake (toString ./.);
             names = builtins.attrNames flake.nixosConfigurations;
             deepEvaluate = builtins.currentSystem == "x86_64-linux";
             activeHost = builtins.getEnv "CURRENT_HOST";
             tryConfig = name: {
               inherit name;
               success = (builtins.tryEval (
                  if deepEvaluate && name == activeHost
                  then flake.nixosConfigurations.''${name}.config.system.build.toplevel.drvPath != ""
                  else flake.nixosConfigurations.''${name}.config.system.build.toplevel != null
                )).success;
            };
          in
            map tryConfig names
        ' 2>/dev/null) || {
          echo ""
          echo "✗ NixOS configuration evaluation command failed"
          exit 1
        }

        NIXOS_FAILED=0
        NIXOS_SKIPPED=0
        if [ -n "$NIXOS_RESULTS" ]; then
          while IFS=: read -r name success; do
            if [ "$success" = "true" ]; then
              echo "  $name ✓"
            elif [[ "$HAS_FACTER" != "true" ]]; then
              case "$name" in
                type-*|installer-*|bootstrap)
                  echo "  $name ⊘ skipped"
                  NIXOS_SKIPPED=$((NIXOS_SKIPPED + 1)) ;;
                *)
                  echo "  $name ✗"
                  NIXOS_FAILED=$((NIXOS_FAILED + 1)) ;;
              esac
            else
              echo "  $name ✗"
              NIXOS_FAILED=$((NIXOS_FAILED + 1))
            fi
          done < <(echo "$NIXOS_RESULTS" | jq -r '.[] | "\(.name):\(.success)"')
        else
          echo "  ⚠ No NixOS results returned (evaluation may have failed silently)"
          NIXOS_FAILED=1
        fi

        echo ""
        echo "Evaluating Darwin configurations..."
        DARWIN_FAILED=0
        if [[ "$(uname)" == "Darwin" ]]; then
          DARWIN_RESULTS=$(nix eval --impure --json --expr '
            let
             flake = builtins.getFlake (toString ./.);
             names = builtins.attrNames flake.darwinConfigurations;
             deepEvaluate = builtins.currentSystem == "aarch64-darwin";
             activeHost = builtins.getEnv "CURRENT_HOST";
             tryConfig = name: {
               inherit name;
               success = (builtins.tryEval (
                  if deepEvaluate && name == activeHost
                  then flake.darwinConfigurations.''${name}.config.system.build.toplevel.drvPath != ""
                  else flake.darwinConfigurations.''${name}.config.system.build.toplevel != null
                )).success;
              };
            in
              map tryConfig names
          ' 2>/dev/null) || {
            echo ""
            echo "✗ Darwin configuration evaluation command failed"
            exit 1
          }

          if [ -n "$DARWIN_RESULTS" ]; then
            while IFS=: read -r name success; do
              if [ "$success" = "true" ]; then echo "  $name ✓"
              else echo "  $name ✗"; DARWIN_FAILED=$((DARWIN_FAILED + 1)); fi
            done < <(echo "$DARWIN_RESULTS" | jq -r '.[] | "\(.name):\(.success)"')
          else
            echo "  ⚠ No Darwin results returned"
            DARWIN_FAILED=1
          fi
        else
          echo "  ⊘ Darwin configs: skipped (not on macOS)"
        fi

        if [ $NIXOS_FAILED -gt 0 ] || [ $DARWIN_FAILED -gt 0 ]; then
          echo ""
          echo "✗ $NIXOS_FAILED NixOS + $DARWIN_FAILED Darwin config(s) failed evaluation"
          exit 1
        fi
        echo ""
        echo "✓ All configurations evaluated successfully"
      '';
    };

    "test:build-checks" = {
      description = "Build all remaining check targets (runCommand eval tests)";
      after = ["test:eval"];
      exec = ''
        set -euo pipefail

        echo "=== Check Targets ==="
        echo "Running nix flake check (builds checks for current system only)."
        echo ""

        nix flake check --max-jobs auto

        echo ""
        echo "✓ All check targets passed"
      '';
    };

    "test:onepassword" = {
      description = "Test 1Password options, guard, and config output (standalone)";
      exec = ''
        set -euo pipefail

        CURRENT_SYSTEM=$(nix eval --impure --expr 'builtins.currentSystem' --raw)
        echo "Running 1Password tests ($CURRENT_SYSTEM)..."
        for test in onepassword-guard onepassword-config-output; do
          echo "--- $test ---"
          nix build ".#checks.''${CURRENT_SYSTEM}.$test" --no-link
          echo "$test: passed"
          echo ""
        done
        echo "All 1Password tests passed"
      '';
    };

    # ============================================
    # LLM / BENCHMARK TASKS
    # ============================================

    # Throughput and stress benchmarks for the local oMLX + Bifrost stack.
    # Run on the serving host (MegamanX) and probe loopback directly so the
    # numbers isolate inference throughput from gateway overhead. Only tools
    # available in the devenv shell are used; timing is whole-second for the
    # macOS/BSD host.
    "benchmark:throughput" = {
      description = "Sweep prompt sizes at concurrency 1 against local oMLX and report tokens/second";
      exec = ''
        set -euo pipefail

        OMLX_URL="''${OMLX_URL:-http://127.0.0.1:8300/v1}"
        MODEL="''${MODEL:-qwen4-35b-a3b}"
        MAX_OUTPUT="''${MAX_OUTPUT:-512}"
        INPUT_TIERS="''${INPUT_TIERS:-512 2048 4096}"
        OUTPUT_DIR="''${OUTPUT_DIR:-./benchmark-results/throughput}"

        echo "=== oMLX single-connection throughput sweep (model: $MODEL) ==="
        mkdir -p "$OUTPUT_DIR"
        : > "$OUTPUT_DIR/metrics.jsonl"

        run_step() {
          input_tokens=$1
          target_chars=$((input_tokens * 4))
          prompt=""
          while [ "''${#prompt}" -lt "$target_chars" ]; do
            prompt="''${prompt}The quick brown fox jumps over the lazy dog. "
          done
          prompt=$(printf '%s' "$prompt" | head -c "$target_chars")

          payload=$(jq -n --arg model "$MODEL" --arg prompt "$prompt" --argjson max_tokens "$MAX_OUTPUT" \
            '{model: $model, messages: [{role: "user", content: $prompt}], stream: false, max_tokens: $max_tokens, temperature: 0}')

          start_ts=$(date +%s)
          response=$(curl -fsS --max-time 300 "$OMLX_URL/chat/completions" \
            -H "Content-Type: application/json" -d "$payload")
          end_ts=$(date +%s)
          elapsed=$((end_ts - start_ts))
          [ "$elapsed" -lt 1 ] && elapsed=1

          prompt_tokens=$(printf '%s' "$response" | jq -r '.usage.prompt_tokens // 0')
          completion_tokens=$(printf '%s' "$response" | jq -r '.usage.completion_tokens // 0')
          total_tokens=$((prompt_tokens + completion_tokens))
          LAST_PROMPT_TOKENS=$prompt_tokens
          LAST_COMPLETION_TOKENS=$completion_tokens
          LAST_ELAPSED=$elapsed

          printf '  [%d prompt tokens] elapsed=%ss prompt=%d completion=%d total=%d\n' \
            "$input_tokens" "$elapsed" "$prompt_tokens" "$completion_tokens" "$total_tokens"
          jq -n --arg model "$MODEL" --argjson input_tokens "$input_tokens" \
            --argjson elapsed_s "$elapsed" --argjson prompt_tokens "$prompt_tokens" \
            --argjson completion_tokens "$completion_tokens" --argjson total_tokens "$total_tokens" \
            '{model: $model, concurrency: 1, input_tokens: $input_tokens, elapsed_s: $elapsed_s, prompt_tokens: $prompt_tokens, completion_tokens: $completion_tokens, total_tokens: $total_tokens}' \
            >> "$OUTPUT_DIR/metrics.jsonl"
        }

        echo "-- warmup request --"
        warmup_payload=$(jq -n --arg model "$MODEL" \
          '{model: $model, messages: [{role: "user", content: "warmup"}], stream: false, max_tokens: 1, temperature: 0}')
        curl -fsS --max-time 60 "$OMLX_URL/chat/completions" \
          -H "Content-Type: application/json" -d "$warmup_payload" > /dev/null

        total_prompt_tokens=0
        total_completion_tokens=0
        total_elapsed=0
        steps=0
        for tier in $INPUT_TIERS; do
          run_step "$tier"
          total_prompt_tokens=$((total_prompt_tokens + LAST_PROMPT_TOKENS))
          total_completion_tokens=$((total_completion_tokens + LAST_COMPLETION_TOKENS))
          total_elapsed=$((total_elapsed + LAST_ELAPSED))
          steps=$((steps + 1))
        done

        echo ""
        echo "=== Summary ==="
        awk -v p="$total_prompt_tokens" -v c="$total_completion_tokens" -v e="$total_elapsed" -v s="$steps" 'BEGIN {
          printf "  steps completed: %d\n", s
          printf "  aggregate tokens/second: %.2f\n", (e > 0 ? (p + c) / e : 0)
          printf "  total tokens: %d\n", p + c
        }'
        echo "Results written to $OUTPUT_DIR/metrics.jsonl"
      '';
    };

    "benchmark:concurrency" = {
      description = "Sweep concurrent request waves against local oMLX and report aggregate throughput";
      exec = ''
        set -uo pipefail

        OMLX_URL="''${OMLX_URL:-http://127.0.0.1:8300/v1}"
        MODEL="''${MODEL:-qwen4-35b-a3b}"
        CONCURRENCY_LEVELS="''${CONCURRENCY_LEVELS:-2 4 8}"
        REQUESTS_PER_LEVEL="''${REQUESTS_PER_LEVEL:-20}"
        MAX_OUTPUT="''${MAX_OUTPUT:-512}"
        OUTPUT_DIR="''${OUTPUT_DIR:-./benchmark-results/concurrency}"
        mkdir -p "$OUTPUT_DIR"
        : > "$OUTPUT_DIR/metrics.jsonl"

        request_worker() {
          concurrency=$1
          request_id=$2
          output_file=$3
          case $((request_id % 3)) in
            0) input_tokens=512 ;;
            1) input_tokens=2048 ;;
            2) input_tokens=4096 ;;
          esac
          target_chars=$((input_tokens * 4))
          prompt=""
          while [ "''${#prompt}" -lt "$target_chars" ]; do
            prompt="''${prompt}The quick brown fox jumps over the lazy dog. "
          done
          prompt=$(printf '%s' "$prompt" | head -c "$target_chars")
          payload=$(jq -n --arg model "$MODEL" --arg prompt "$prompt" --argjson max_tokens "$MAX_OUTPUT" \
            '{model: $model, messages: [{role: "user", content: $prompt}], stream: false, max_tokens: $max_tokens, temperature: 0}')
          start_ts=$(date +%s)
          if response=$(curl -fsS --max-time 300 "$OMLX_URL/chat/completions" \
            -H "Content-Type: application/json" -d "$payload"); then
            ok=true
          else
            response='{}'
            ok=false
          fi
          end_ts=$(date +%s)
          elapsed=$((end_ts - start_ts))
          [ "$elapsed" -lt 1 ] && elapsed=1
          prompt_tokens=$(printf '%s' "$response" | jq -r '.usage.prompt_tokens // 0' 2>/dev/null || echo 0)
          completion_tokens=$(printf '%s' "$response" | jq -r '.usage.completion_tokens // 0' 2>/dev/null || echo 0)
          jq -n --arg model "$MODEL" --argjson concurrency "$concurrency" \
            --argjson request_id "$request_id" --argjson input_tokens "$input_tokens" \
            --argjson elapsed_s "$elapsed" --argjson prompt_tokens "$prompt_tokens" \
            --argjson completion_tokens "$completion_tokens" --argjson ok "$ok" \
            '{model: $model, concurrency: $concurrency, request_id: $request_id, input_tokens: $input_tokens, elapsed_s: $elapsed_s, prompt_tokens: $prompt_tokens, completion_tokens: $completion_tokens, ok: $ok}' \
            >> "$output_file"
        }

        echo "=== oMLX concurrent throughput sweep (model: $MODEL) ==="
        echo "Requests per level: $REQUESTS_PER_LEVEL"
        for concurrency in $CONCURRENCY_LEVELS; do
          level_file="$OUTPUT_DIR/level-$concurrency.jsonl"
          : > "$level_file"
          echo "-- concurrency $concurrency --"
          level_start=$(date +%s)
          request_id=1
          while [ "$request_id" -le "$REQUESTS_PER_LEVEL" ]; do
            worker=0
            while [ "$worker" -lt "$concurrency" ] && [ "$request_id" -le "$REQUESTS_PER_LEVEL" ]; do
              request_worker "$concurrency" "$request_id" "$level_file" &
              request_id=$((request_id + 1))
              worker=$((worker + 1))
            done
            wait
          done
          level_end=$(date +%s)
          wall_elapsed=$((level_end - level_start))
          [ "$wall_elapsed" -lt 1 ] && wall_elapsed=1
          cat "$level_file" >> "$OUTPUT_DIR/metrics.jsonl"
          completed=$(jq -s '[.[] | select(.ok == true)] | length' "$level_file")
          failed=$(jq -s '[.[] | select(.ok != true)] | length' "$level_file")
          prompt_tokens=$(jq -s '[.[] | select(.ok == true) | .prompt_tokens] | add // 0' "$level_file")
          completion_tokens=$(jq -s '[.[] | select(.ok == true) | .completion_tokens] | add // 0' "$level_file")
          total_tokens=$((prompt_tokens + completion_tokens))
          awk -v c="$concurrency" -v done="$completed" -v total="$REQUESTS_PER_LEVEL" \
            -v failed="$failed" -v tokens="$total_tokens" -v elapsed="$wall_elapsed" 'BEGIN {
              printf "  completed %d/%d (failed %d), wall %ss, aggregate throughput %.2f tokens/s\n", done, total, failed, elapsed, tokens / elapsed
            }'
        done
        echo "Results written to $OUTPUT_DIR/metrics.jsonl"
      '';
    };

    "benchmark:cache-stress" = {
      description = "Compare cold and repeated-prefix warm requests against local oMLX";
      exec = ''
        set -uo pipefail

        OMLX_URL="''${OMLX_URL:-http://127.0.0.1:8300/v1}"
        MODEL="''${MODEL:-qwen4-35b-a3b}"
        TRIALS="''${TRIALS:-3}"
        PREFIX_TOKENS="''${PREFIX_TOKENS:-2048}"
        MAX_OUTPUT="''${MAX_OUTPUT:-256}"
        OUTPUT_DIR="''${OUTPUT_DIR:-./benchmark-results/cache-stress}"
        mkdir -p "$OUTPUT_DIR"
        : > "$OUTPUT_DIR/metrics.jsonl"

        run_request() {
          payload=$1
          LAST_START=$(date +%s)
          if LAST_RESPONSE=$(curl -fsS --max-time 300 "$OMLX_URL/chat/completions" \
            -H "Content-Type: application/json" -d "$payload"); then
            LAST_OK=true
          else
            LAST_RESPONSE='{}'
            LAST_OK=false
          fi
          LAST_END=$(date +%s)
          LAST_ELAPSED=$((LAST_END - LAST_START))
          [ "$LAST_ELAPSED" -lt 1 ] && LAST_ELAPSED=1
        }

        echo "=== oMLX prefix-cache cold/warm comparison (model: $MODEL, trials: $TRIALS) ==="
        trial=1
        while [ "$trial" -le "$TRIALS" ]; do
          prefix="trial-$trial "
          target_chars=$((PREFIX_TOKENS * 4))
          while [ "''${#prefix}" -lt "$target_chars" ]; do
            prefix="''${prefix}The quick brown fox jumps over the lazy dog. "
          done
          prefix=$(printf '%s' "$prefix" | head -c "$target_chars")
          payload=$(jq -n --arg model "$MODEL" --arg prefix "$prefix" --argjson max_tokens "$MAX_OUTPUT" \
            '{model: $model, messages: [{role: "system", content: $prefix}, {role: "user", content: "Summarize the preceding text briefly."}], stream: false, max_tokens: $max_tokens, temperature: 0}')

          echo "-- trial $trial: cold request --"
          run_request "$payload"
          cold_elapsed=$LAST_ELAPSED
          cold_ok=$LAST_OK
          cold_prompt=$(printf '%s' "$LAST_RESPONSE" | jq -r '.usage.prompt_tokens // 0' 2>/dev/null || echo 0)
          cold_completion=$(printf '%s' "$LAST_RESPONSE" | jq -r '.usage.completion_tokens // 0' 2>/dev/null || echo 0)
          printf '  cold: %ss (ok=%s)\n' "$cold_elapsed" "$cold_ok"

          echo "-- trial $trial: warm request --"
          run_request "$payload"
          warm_elapsed=$LAST_ELAPSED
          warm_ok=$LAST_OK
          warm_prompt=$(printf '%s' "$LAST_RESPONSE" | jq -r '.usage.prompt_tokens // 0' 2>/dev/null || echo 0)
          warm_completion=$(printf '%s' "$LAST_RESPONSE" | jq -r '.usage.completion_tokens // 0' 2>/dev/null || echo 0)
          printf '  warm: %ss (ok=%s)\n' "$warm_elapsed" "$warm_ok"

          jq -n --arg model "$MODEL" --argjson trial "$trial" \
            --argjson prefix_tokens "$PREFIX_TOKENS" --argjson cold_elapsed_s "$cold_elapsed" \
            --argjson warm_elapsed_s "$warm_elapsed" --argjson cold_prompt_tokens "$cold_prompt" \
            --argjson cold_completion_tokens "$cold_completion" --argjson warm_prompt_tokens "$warm_prompt" \
            --argjson warm_completion_tokens "$warm_completion" --argjson cold_ok "$cold_ok" \
            --argjson warm_ok "$warm_ok" \
            '{model: $model, trial: $trial, prefix_tokens_target: $prefix_tokens, cold_elapsed_s: $cold_elapsed_s, warm_elapsed_s: $warm_elapsed_s, cold_prompt_tokens: $cold_prompt_tokens, cold_completion_tokens: $cold_completion_tokens, warm_prompt_tokens: $warm_prompt_tokens, warm_completion_tokens: $warm_completion_tokens, cold_ok: $cold_ok, warm_ok: $warm_ok}' \
            >> "$OUTPUT_DIR/metrics.jsonl"
          trial=$((trial + 1))
        done

        jq -s 'if length == 0 then {} else {trials: length, average_cold_seconds: ([.[].cold_elapsed_s] | add / length), average_warm_seconds: ([.[].warm_elapsed_s] | add / length)} end' \
          "$OUTPUT_DIR/metrics.jsonl" | tee "$OUTPUT_DIR/summary.json"
        echo "Results written to $OUTPUT_DIR"
      '';
    };

    "benchmark:gateway-overhead" = {
      description = "Compare direct oMLX and Bifrost throughput at concurrency 1, 2, and 4";
      exec = ''
        set -uo pipefail

        OMLX_URL="''${OMLX_URL:-http://127.0.0.1:8300/v1}"
        BIFROST_URL="''${BIFROST_URL:-http://megamanx:8081/v1}"
        BIFROST_API_KEY="''${BIFROST_API_KEY:-}"
        MODEL="''${MODEL:-qwen4-35b-a3b}"
        CONCURRENCY_LEVELS="''${CONCURRENCY_LEVELS:-1 2 4}"
        REQUESTS_PER_LEVEL="''${REQUESTS_PER_LEVEL:-20}"
        MAX_OUTPUT="''${MAX_OUTPUT:-512}"
        OUTPUT_DIR="''${OUTPUT_DIR:-./benchmark-results/gateway-overhead}"
        mkdir -p "$OUTPUT_DIR"
        : > "$OUTPUT_DIR/metrics.jsonl"

        request_worker() {
          endpoint=$1
          route_model=$2
          concurrency=$3
          request_id=$4
          output_file=$5
          case $((request_id % 3)) in
            0) input_tokens=512 ;;
            1) input_tokens=2048 ;;
            2) input_tokens=4096 ;;
          esac
          target_chars=$((input_tokens * 4))
          prompt=""
          while [ "''${#prompt}" -lt "$target_chars" ]; do
            prompt="''${prompt}The quick brown fox jumps over the lazy dog. "
          done
          prompt=$(printf '%s' "$prompt" | head -c "$target_chars")
          payload=$(jq -n --arg model "$route_model" --arg prompt "$prompt" --argjson max_tokens "$MAX_OUTPUT" \
            '{model: $model, messages: [{role: "user", content: $prompt}], stream: false, max_tokens: $max_tokens, temperature: 0}')
          start_ts=$(date +%s)
          if [ "$label" = "bifrost" ] && [ -n "$BIFROST_API_KEY" ]; then
            request_result=$(curl -fsS --max-time 300 "$endpoint/chat/completions" \
              -H "Content-Type: application/json" -H "x-api-key: $BIFROST_API_KEY" -d "$payload")
            request_status=$?
          else
            request_result=$(curl -fsS --max-time 300 "$endpoint/chat/completions" \
              -H "Content-Type: application/json" -d "$payload")
            request_status=$?
          fi
          if [ "$request_status" -eq 0 ]; then
            response=$request_result
            ok=true
          else
            response='{}'
            ok=false
          fi
          end_ts=$(date +%s)
          elapsed=$((end_ts - start_ts))
          [ "$elapsed" -lt 1 ] && elapsed=1
          prompt_tokens=$(printf '%s' "$response" | jq -r '.usage.prompt_tokens // 0' 2>/dev/null || echo 0)
          completion_tokens=$(printf '%s' "$response" | jq -r '.usage.completion_tokens // 0' 2>/dev/null || echo 0)
          jq -n --arg model "$MODEL" --argjson concurrency "$concurrency" \
            --argjson request_id "$request_id" --argjson input_tokens "$input_tokens" \
            --argjson elapsed_s "$elapsed" --argjson prompt_tokens "$prompt_tokens" \
            --argjson completion_tokens "$completion_tokens" --argjson ok "$ok" \
            '{model: $model, concurrency: $concurrency, request_id: $request_id, input_tokens: $input_tokens, elapsed_s: $elapsed_s, prompt_tokens: $prompt_tokens, completion_tokens: $completion_tokens, ok: $ok}' \
            >> "$output_file"
        }

        run_endpoint_level() {
          endpoint=$1
          route_model=$2
          label=$3
          concurrency=$4
          level_file="$OUTPUT_DIR/$label-$concurrency.jsonl"
          : > "$level_file"
          request_id=1
          level_start=$(date +%s)
          while [ "$request_id" -le "$REQUESTS_PER_LEVEL" ]; do
            worker=0
            while [ "$worker" -lt "$concurrency" ] && [ "$request_id" -le "$REQUESTS_PER_LEVEL" ]; do
              request_worker "$endpoint" "$route_model" "$concurrency" "$request_id" "$level_file" &
              request_id=$((request_id + 1))
              worker=$((worker + 1))
            done
            wait
          done
          level_end=$(date +%s)
          wall_elapsed=$((level_end - level_start))
          [ "$wall_elapsed" -lt 1 ] && wall_elapsed=1
          cat "$level_file" >> "$OUTPUT_DIR/metrics.jsonl"
          completed=$(jq -s '[.[] | select(.ok == true)] | length' "$level_file")
          failed=$(jq -s '[.[] | select(.ok != true)] | length' "$level_file")
          prompt_tokens=$(jq -s '[.[] | select(.ok == true) | .prompt_tokens] | add // 0' "$level_file")
          completion_tokens=$(jq -s '[.[] | select(.ok == true) | .completion_tokens] | add // 0' "$level_file")
          total_tokens=$((prompt_tokens + completion_tokens))
          throughput=$(awk -v tokens="$total_tokens" -v elapsed="$wall_elapsed" 'BEGIN { printf "%.2f", tokens / elapsed }')
          printf '  %-8s concurrency=%s requests=%s/%s failed=%s wall=%ss throughput=%s tokens/s\n' \
            "$label" "$concurrency" "$completed" "$REQUESTS_PER_LEVEL" "$failed" "$wall_elapsed" "$throughput"
          jq -n --arg model "$MODEL" --arg endpoint "$label" --argjson concurrency "$concurrency" \
            --argjson wall_elapsed_s "$wall_elapsed" --argjson completed "$completed" \
            --argjson failed "$failed" --argjson prompt_tokens "$prompt_tokens" \
            --argjson completion_tokens "$completion_tokens" --argjson throughput_tokens_per_second "$throughput" \
            '{model: $model, endpoint: $endpoint, concurrency: $concurrency, wall_elapsed_s: $wall_elapsed_s, completed: $completed, failed: $failed, prompt_tokens: $prompt_tokens, completion_tokens: $completion_tokens, throughput_tokens_per_second: $throughput_tokens_per_second}' \
            >> "$OUTPUT_DIR/summary.jsonl"
        }

        : > "$OUTPUT_DIR/summary.jsonl"
        echo "=== Direct oMLX vs Bifrost throughput comparison ==="
        echo "oMLX: $OMLX_URL"
        echo "Bifrost: $BIFROST_URL"
        for concurrency in $CONCURRENCY_LEVELS; do
          echo "-- concurrency $concurrency --"
          run_endpoint_level "$OMLX_URL" "$MODEL" "omlx" "$concurrency"
          run_endpoint_level "$BIFROST_URL" "omlx/$MODEL" "bifrost" "$concurrency"
        done
        echo "Results written to $OUTPUT_DIR"
      '';
    };

    "smoke:llm-stack" = {
      description = "Smoke test the local LLM stack (oMLX + Bifrost)";
      exec = ''
        set -euo pipefail

        BIFROST_URL="''${BIFROST_URL:-http://bifrost.internal/v1}"
        OMLX_URL="''${OMLX_URL:-http://localhost:8300/v1}"
        MODEL="''${MODEL:-qwen4-35b-a3b}"
        TIMEOUT="''${TIMEOUT:-120}"

        echo "=== LLM Stack Smoke Test ==="
        echo "oMLX:      $OMLX_URL"
        echo "bifrost:   $BIFROST_URL"
        echo "model:     $MODEL"
        echo ""

        echo "-- oMLX /v1/models --"
        curl -sf --max-time "$TIMEOUT" "$OMLX_URL/models" | jq -e '.data | length > 0'
        echo "oMLX models OK"
        echo ""

        echo "-- oMLX /v1/chat/completions --"
        curl -sf --max-time "$TIMEOUT" "$OMLX_URL/chat/completions" \
          -H "Content-Type: application/json" \
          -d "{\"model\":\"$MODEL\",\"messages\":[{\"role\":\"user\",\"content\":\"Say OK\"}],\"max_tokens\":40}" \
          | jq -e '(.choices[0].message.content != null) or (.choices[0].message.reasoning_content != null)'
        echo "oMLX chat completion OK"
        echo ""

        echo "-- bifrost /v1/models --"
        curl -sf --max-time "$TIMEOUT" "$BIFROST_URL/models" | jq -e '.data | length > 0'
        echo "bifrost models OK"
        echo ""

        echo "-- bifrost /v1/chat/completions --"
        curl -sf --max-time "$TIMEOUT" "$BIFROST_URL/chat/completions" \
          -H "Content-Type: application/json" \
          -d "{\"model\":\"omlx/$MODEL\",\"messages\":[{\"role\":\"user\",\"content\":\"Say OK\"}],\"max_tokens\":40}" \
          | jq -e '(.choices[0].message.content != null) or (.choices[0].message.reasoning_content != null)'
        echo "bifrost chat completion OK"
        echo ""

        echo "=== LLM stack smoke test passed ==="
      '';
    };
  };

  # See full reference at https://devenv.sh/reference/options/
}
