{pkgs, ...}: let
  inherit (pkgs) lib;
  testConfig = lib.evalModules {
    specialArgs = {inherit pkgs;};
    modules = [
      ({...}: {
        options = {
          nix.settings = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = {};
          };
          system.activationScripts = lib.mkOption {
            type = lib.types.attrsOf (lib.types.submodule ({...}: {
              options = {
                text = lib.mkOption {
                  type = lib.types.str;
                  default = "";
                };
                deps = lib.mkOption {
                  type = lib.types.listOf lib.types.str;
                  default = [];
                };
                supportsDryActivation = lib.mkOption {
                  type = lib.types.bool;
                  default = false;
                };
              };
            }));
            default = {};
          };
          system.build.toplevel = lib.mkOption {
            type = lib.types.str;
            default = "/nix/store/test-system";
          };
          system.configurationRevision = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
          };
          myConfig = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = {};
          };
          systemd.services = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = {};
          };
          systemd.timers = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = {};
          };
        };
        config.myConfig.autoUpgrade.flakeUrl = "github:test/config#test";
      })
      ../modules/nixos/nix-garbage-collection.nix
    ];
  };
  minimalConfig = lib.evalModules {
    specialArgs = {inherit pkgs;};
    modules = [
      ({...}: {
        options = {
          system.activationScripts = lib.mkOption {
            type = lib.types.attrsOf (lib.types.submodule ({...}: {
              options = {
                text = lib.mkOption {
                  type = lib.types.str;
                  default = "";
                };
                deps = lib.mkOption {
                  type = lib.types.listOf lib.types.str;
                  default = [];
                };
                supportsDryActivation = lib.mkOption {
                  type = lib.types.bool;
                  default = false;
                };
              };
            }));
            default = {};
          };
          system.configurationRevision = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
          };
          nix.settings = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = {};
          };
          systemd.services = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = {};
          };
          systemd.timers = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = {};
          };
        };
      })
      ../modules/nixos/nix-garbage-collection.nix
    ];
  };
  config = testConfig.config;
  activationScript = config.system.activationScripts.nixGenerationMetadata.text;
  retentionScript = config.systemd.services.nix-generation-retention.script;
  evaluationTest = pkgs.runCommand "test-nixos-garbage-collection-evaluation" {} ''
    set -euo pipefail
    ${
      if config.nix.settings.min-free == 10 * 1024 * 1024 * 1024
      then ""
      else "exit 1"
    }
    ${
      if config.nix.settings.max-free == 20 * 1024 * 1024 * 1024
      then ""
      else "exit 1"
    }
    ${
      if config.systemd.timers.nix-generation-retention.timerConfig.OnCalendar == "daily"
      then ""
      else "exit 1"
    }
    ${
      if config.systemd.services.nix-generation-retention.serviceConfig.Type == "oneshot"
      then ""
      else "exit 1"
    }
    ${
      if minimalConfig.config.nix.settings.min-free == 10 * 1024 * 1024 * 1024
      then ""
      else "exit 1"
    }
    ${
      if lib.hasInfix "generation" activationScript && lib.hasInfix "activationTime" activationScript && lib.hasInfix "flakeTarget" activationScript && lib.hasInfix "configurationRevision" activationScript && lib.hasInfix "toplevel" activationScript
      then ""
      else "exit 1"
    }
    ${
      if lib.hasInfix "48" retentionScript && lib.hasInfix "--delete-generations" retentionScript && lib.hasInfix "nix-collect-garbage" retentionScript && lib.hasInfix "(current)" retentionScript
      then ""
      else "exit 1"
    }
    touch $out
  '';
  behaviorTest =
    pkgs.runCommand "test-nixos-generation-retention-behavior" {
      nativeBuildInputs = [pkgs.bash pkgs.coreutils pkgs.gnused pkgs.gnugrep pkgs.jq];
    } ''
      set -euo pipefail
      mkdir -p bin metadata state
      cat > bin/nix-env <<'SH'
      #!/bin/sh
      case " $* " in
        *" --list-generations "*) cat "$GENERATION_LIST" ;;
        *) printf '%s\n' "$*" >> "$COMMAND_LOG" ;;
      esac
      SH
      cat > bin/nix-collect-garbage <<'SH'
      #!/bin/sh
      printf 'gc\n' >> "$COMMAND_LOG"
      SH
      chmod +x bin/nix-env bin/nix-collect-garbage
      cat > generations <<'GENS'
      1 2024-01-01 10:00:00
      2 2024-01-02 10:00:00
      3 2024-01-03 10:00:00
      4 2024-01-04 10:00:00
      5 2024-01-05 10:00:00
      6 2024-01-06 10:00:00
      7 2024-01-07 10:00:00
      8 2024-01-08 10:00:00
      9 2024-01-09 10:00:00
      10 2024-01-10 10:00:00 (current)
      GENS
      cat > rollback-generations <<'GENS'
      1 2024-01-01 10:00:00
      2 2024-01-02 10:00:00
      3 2024-01-03 10:00:00
      4 2024-01-04 10:00:00
      5 2024-01-05 10:00:00
      6 2024-01-06 10:00:00
      7 2024-01-07 10:00:00
      8 2024-01-08 10:00:00
      9 2024-01-09 10:00:00 (current)
      10 2024-01-10 10:00:00
      GENS
      export PATH="$PWD/bin:${pkgs.bash}/bin:${pkgs.coreutils}/bin:${pkgs.gawk}/bin:${pkgs.gnused}/bin:${pkgs.gnugrep}/bin:${pkgs.jq}/bin:${pkgs.nix}/bin"
      export NIX_GENERATION_RETENTION_RUNTIME_PATH="$PWD/bin:${pkgs.bash}/bin:${pkgs.coreutils}/bin:${pkgs.gawk}/bin:${pkgs.gnugrep}/bin:${pkgs.jq}/bin"
      export HOME="$PWD/home"
      export NIX_STATE_DIR="$PWD/nix-state"
      export GENERATION_LIST="$PWD/generations"
      export COMMAND_LOG="$PWD/commands"
      export NIXOS_SYSTEM_PROFILE="$PWD/system-profile"
      export NIX_GENERATION_METADATA_DIR="$PWD/metadata"
      export NIX_GENERATION_RETENTION_STATE_DIR="$PWD/state"

      write_metadata() {
        generation="$1"
        activated="$2"
        jq -n --arg activationTime "$activated" '{activationTime: $activationTime}' > "metadata/$generation.json"
      }
      run_retention() {
        : > "$COMMAND_LOG"
        ${pkgs.bash}/bin/bash -c ${lib.escapeShellArg retentionScript}
      }

      # A generation younger than 48 hours must not prune or invoke normal GC.
      future_activation=$(date -u -d '+1 hour' '+%Y-%m-%dT%H:%M:%SZ')
      write_metadata 10 "$future_activation"
      run_retention
      ${pkgs.coreutils}/bin/test ! -s "$COMMAND_LOG"

      # An active generation that is not newest indicates rollback: skip safely.
      GENERATION_LIST="$PWD/rollback-generations"
      write_metadata 9 '2024-01-01T10:00:00Z'
      run_retention
      ${pkgs.coreutils}/bin/test ! -s "$COMMAND_LOG"
      GENERATION_LIST="$PWD/generations"

      # First run seeds current + four newest existing generations.
      write_metadata 10 '2024-01-01T10:00:00Z'
      run_retention
      ${pkgs.gnugrep}/bin/grep -Fx -- '--profile '"$PWD/system-profile"' --delete-generations 1 2 3 4 5' "$COMMAND_LOG"
      ${pkgs.gnugrep}/bin/grep -Fx 'gc' "$COMMAND_LOG"
      ${pkgs.coreutils}/bin/test -f state/initialized

      # After an update, later runs keep current plus positions 2-5 oldest-to-newest.
      cat > generations <<'GENS'
      6 2024-01-06 10:00:00
      7 2024-01-07 10:00:00
      8 2024-01-08 10:00:00
      9 2024-01-09 10:00:00
      10 2024-01-10 10:00:00
      11 2024-01-11 10:00:00 (current)
      GENS
      write_metadata 11 '2024-01-01T10:00:00Z'
      : > "$COMMAND_LOG"
      run_retention
      ${pkgs.gnugrep}/bin/grep -Fx -- '--profile '"$PWD/system-profile"' --delete-generations 6' "$COMMAND_LOG"
      ${pkgs.gnugrep}/bin/grep -Fx 'gc' "$COMMAND_LOG"
      ${pkgs.coreutils}/bin/touch $out
    '';
in {
  inherit evaluationTest behaviorTest;
}
