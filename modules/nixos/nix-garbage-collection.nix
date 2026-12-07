{
  config,
  lib,
  pkgs,
  ...
}: let
  profile = "/nix/var/nix/profiles/system";
  metadataDirectory = "/var/lib/nix-generation-retention/generations";
  stateDirectory = "/var/lib/nix-generation-retention";
  runtimePath = lib.makeBinPath [pkgs.bash pkgs.coreutils pkgs.gawk pkgs.jq pkgs.nix];
  metadataActivation = ''
    export PATH=${lib.escapeShellArg runtimePath}:"$PATH"
    export HOME=/root
    export NIX_STATE_DIR=/nix/var/nix
    export NIXOS_FLAKE_TARGET=${lib.escapeShellArg (
      if config ? myConfig
      then ((config.myConfig.autoUpgrade or {}).flakeUrl or "")
      else ""
    )}
    export NIXOS_CONFIGURATION_REVISION=${lib.escapeShellArg (config.system.configurationRevision or "")}
    profile=${lib.escapeShellArg profile}
    metadata_directory=${lib.escapeShellArg metadataDirectory}
    # Activation scripts run before NixOS links /run/current-system to the new
    # toplevel. systemConfig is the activation script's exact target.
    system_config="$systemConfig"
    install -d -m 0755 "$metadata_directory"
    generation=$(nix-env --profile "$profile" --list-generations | awk '$0 ~ /\(current\)/ {print $1; exit}')
    if [ -n "$generation" ]; then
      target_toplevel=$(readlink -f "$system_config")
      active_toplevel=$(readlink -f /run/current-system 2>/dev/null || true)
      metadata="$metadata_directory/$generation.json"
      recorded_toplevel=$(jq -r '.toplevel // empty' "$metadata" 2>/dev/null || true)
      # Activation scripts run on boot as well as on switches. Preserve the
      # original timestamp on boot, but refresh it when this generation becomes
      # active after a switch or rollback.
      if [ ! -r "$metadata" ] || [ "$active_toplevel" != "$target_toplevel" ] || [ "$recorded_toplevel" != "$target_toplevel" ]; then
        temporary="$metadata_directory/.$generation.json.$$"
        existing_metadata=$(jq -c 'del(.activationTime, .toplevel)' "$metadata" 2>/dev/null || echo '{}')
        activation_time="$(date -u --iso-8601=seconds)"
        if [ "$active_toplevel" = "$target_toplevel" ] && [ -r "$metadata" ]; then
          activation_time=$(jq -r '.activationTime // empty' "$metadata")
          [ -n "$activation_time" ] || activation_time="$(date -u --iso-8601=seconds)"
        fi
        jq -n \
          --argjson existing "$existing_metadata" \
          --arg generation "$generation" \
          --arg activationTime "$activation_time" \
          --arg flakeTarget "$NIXOS_FLAKE_TARGET" \
          --arg configurationRevision "$NIXOS_CONFIGURATION_REVISION" \
          --arg toplevel "$target_toplevel" \
          '$existing + {generation: ($generation | tonumber), activationTime: $activationTime,
            flakeTarget: (if $flakeTarget == "" then null else $flakeTarget end),
            configurationRevision: (if $configurationRevision == "" then null else $configurationRevision end),
            toplevel: $toplevel}' > "$temporary"
        chmod 0644 "$temporary"
        mv -f "$temporary" "$metadata"
      fi
    else
      echo "Could not determine active NixOS generation; skipping activation metadata" >&2
    fi
  '';
  retentionScript = ''
    set -euo pipefail
    export PATH="''${NIX_GENERATION_RETENTION_RUNTIME_PATH:-${runtimePath}}:$PATH"
    export HOME=/root
    export NIX_STATE_DIR=/nix/var/nix
    profile="''${NIXOS_SYSTEM_PROFILE:-${profile}}"
    metadata_directory="''${NIX_GENERATION_METADATA_DIR:-${metadataDirectory}}"
    state_directory="''${NIX_GENERATION_RETENTION_STATE_DIR:-${stateDirectory}}"

    generations=()
    current_generation=""
    while read -r generation _rest; do
      [[ "$generation" =~ ^[0-9]+$ ]] || continue
      generations+=("$generation")
      if [[ "$_rest" == *"(current)"* ]]; then
        current_generation="$generation"
      fi
    done < <(nix-env --profile "$profile" --list-generations)

    if [[ -z "$current_generation" || ''${#generations[@]} -eq 0 ]]; then
      echo "Could not determine current NixOS system generation; skipping retention" >&2
      exit 0
    fi
    if [[ "''${generations[-1]}" != "$current_generation" ]]; then
      echo "Active NixOS generation $current_generation is not newest; skipping retention after rollback"
      exit 0
    fi

    metadata="$metadata_directory/$current_generation.json"
    if [[ ! -r "$metadata" ]]; then
      echo "Activation metadata missing for generation $current_generation; skipping retention" >&2
      exit 0
    fi
    activation_time=$(jq -r '.activationTime // empty' "$metadata")
    if [[ -z "$activation_time" ]] || ! activation_epoch=$(date -u -d "$activation_time" +%s 2>/dev/null); then
      echo "Activation time invalid for generation $current_generation; skipping retention" >&2
      exit 0
    fi
    now=$(date -u +%s)
    if (( now - activation_epoch < 172800 )); then
      echo "Generation $current_generation has been active for less than 48 hours; skipping retention"
      exit 0
    fi

    mkdir -p "$state_directory"
    keep=()
    if [[ ! -e "$state_directory/initialized" ]]; then
      start=$(( ''${#generations[@]} > 5 ? ''${#generations[@]} - 5 : 0 ))
      keep=()
      for ((index = start; index < ''${#generations[@]}; index++)); do
        keep+=("''${generations[$index]}")
      done
      echo "Seeding retained system generations"
    else
      keep+=("$current_generation")
      start=1
      end=$(( ''${#generations[@]} < 5 ? ''${#generations[@]} : 5 ))
      for ((index = start; index < end; index++)); do
        keep+=("''${generations[$index]}")
      done
    fi

    retained=" $(IFS=' '; echo "''${keep[*]}") "
    remove=()
    for generation in "''${generations[@]}"; do
      if [[ "$retained" != *" $generation "* ]]; then
        remove+=("$generation")
      fi
    done
    if (( ''${#remove[@]} > 0 )); then
      nix-env --profile "$profile" --delete-generations "''${remove[@]}"
    fi
    nix-collect-garbage
    touch "$state_directory/initialized"
  '';
in {
  nix.settings = {
    min-free = 10 * 1024 * 1024 * 1024;
    max-free = 20 * 1024 * 1024 * 1024;
  };

  system.activationScripts.nixGenerationMetadata.text = metadataActivation;

  systemd.services.nix-generation-retention = {
    description = "Retain buffered NixOS system generations";
    serviceConfig = {
      Type = "oneshot";
    };
    environment.NIX_GENERATION_RETENTION_RUNTIME_PATH = runtimePath;
    environment.HOME = "/root";
    preStart = "install -d -m 0755 ${stateDirectory} ${metadataDirectory}";
    script = retentionScript;
  };

  systemd.timers.nix-generation-retention = {
    description = "Daily NixOS system generation retention";
    wantedBy = ["timers.target"];
    timerConfig = {
      OnCalendar = "daily";
      Persistent = true;
      Unit = "nix-generation-retention.service";
    };
  };
}
