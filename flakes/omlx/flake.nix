{
  description = "oMLX packaged from upstream GitHub source (in-repo flake)";

  inputs = {
    # Pin to the nixpkgs revision used by the parent system flake.
    nixpkgs.url = "github:NixOS/nixpkgs/78cc855faf4382e44b781c23bf9f456b924ef0e2";
    flake-parts.url = "github:hercules-ci/flake-parts";
  };

  outputs = inputs @ {flake-parts, ...}:
    flake-parts.lib.mkFlake {inherit inputs;} {
      systems = ["aarch64-darwin" "x86_64-darwin"];

      perSystem = {pkgs, ...}: let
        omlx = pkgs.callPackage ./package.nix {};
        smoke = pkgs.writeShellApplication {
          name = "omlx-smoke";
          runtimeInputs = [omlx pkgs.curl];
          text = ''
            set -euo pipefail
            port=18300
            workdir="$(mktemp -d)"
            server_pid=""
            cleanup() {
              if [ -n "$server_pid" ]; then
                kill "$server_pid" 2>/dev/null || true
                wait "$server_pid" 2>/dev/null || true
              fi
              rm -rf "$workdir"
            }
            trap cleanup EXIT
            mkdir -p "$workdir/models" "$workdir/home"

            HOME="$workdir/home" omlx serve \
              --model-dir "$workdir/models" \
              --host 127.0.0.1 \
              --port "$port" \
              --no-cache \
              --memory-guard off \
              --log-level warning \
              >"$workdir/server.log" 2>&1 &
            server_pid=$!

            for attempt in $(seq 1 60); do
              if ! kill -0 "$server_pid" 2>/dev/null; then
                cat "$workdir/server.log"
                echo "oMLX exited before the health endpoint became ready" >&2
                exit 1
              fi
              if curl --silent --fail --max-time 2 "http://127.0.0.1:$port/health" \
                  >"$workdir/health.json"; then
                cat "$workdir/health.json"
                echo "oMLX flake runtime smoke test passed"
                exit 0
              fi
              sleep 2
            done

            cat "$workdir/server.log"
            echo "oMLX health endpoint did not become ready within 120 seconds" >&2
            exit 1
          '';
        };
      in {
        packages = {
          default = omlx;
          inherit omlx;
        };
        apps.default = {
          type = "app";
          program = "${omlx}/bin/omlx";
        };
        apps.smoke = {
          type = "app";
          program = "${smoke}/bin/omlx-smoke";
        };
      };

      flake = {
        overlays.default = final: _prev: {
          omlx = final.callPackage ./package.nix {};
        };

        darwinModules = {
          default = ./darwin-module.nix;
          omlx = ./darwin-module.nix;
        };
      };
    };
}
