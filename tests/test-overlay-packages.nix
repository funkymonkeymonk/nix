# Overlay package build/instantiation tests
#
# Verifies the custom packages defined in overlays/default.nix (backed by
# packages/<name>/default.nix) actually build and produce a working binary
# on PATH. Each package is fetched from an external source (crates.io via
# fetchFromGitHub, npm registry via fetchurl) and could silently break on
# a nixpkgs bump, a hash mismatch, or an upstream release removing the
# expected binary -- these tests catch that at eval/build time rather than
# at `darwin-rebuild switch` time on a real machine.
{pkgs, ...}: {
  # Test that the Qwen4 35B A3B 4-bit checkpoint is available as an overlay package.
  qwen4PackageTest =
    pkgs.runCommand "test-qwen4-4bit-package"
    {}
    ''
      echo "=== Testing Qwen4 35B A3B 4-bit package ==="
      if [ "${pkgs.qwen4-35B-A3B-4bit.pname}" = "qwen4-35B-A3B-4bit" ]; then
        echo "  package name = qwen4-35B-A3B-4bit: OK"
      else
        echo "  FAIL: unexpected package name"
        exit 1
      fi
      touch $out
    '';

  # Test that rtk (Rust Token Killer CLI proxy) builds and its binary works
  rtkPackageTest =
    pkgs.runCommand "test-rtk-package"
    {
      nativeBuildInputs = [pkgs.rtk];
    }
    ''
      echo "=== Testing rtk package ==="

      if command -v rtk > /dev/null 2>&1; then
        echo "  rtk binary found: OK"
      else
        echo "  rtk binary NOT FOUND!"
        exit 1
      fi

      # --help should exit 0 and print usage without needing network access
      if rtk --help > /dev/null 2>&1; then
        echo "  rtk --help exits successfully: OK"
      else
        echo "  rtk --help failed!"
        exit 1
      fi

      echo "rtk package test passed"
      touch $out
    '';

  # Test that jj-hooks is fetched from its current standalone release and
  # provides the jj-hp / jj-hooks binaries used by the Home Manager config.
  jjHooksPackageTest = let
    package = pkgs.jj-hooks;
    sourceUrl = builtins.head package.src.drvAttrs.urls;
  in
    assert package.version == "0.6.0";
    assert pkgs.lib.hasPrefix "https://github.com/mattwilkinsonn/jj-hooks/releases/download/v0.6.0/" sourceUrl;
      pkgs.runCommand "test-jj-hooks-package"
      {
        nativeBuildInputs = [package];
      }
      ''
        jj-hp --help >/dev/null
        jj-hooks --help >/dev/null
        touch $out
      '';

  # Test that the pinned Jellyfin Webhook plugin release contains the server
  # plugin assembly and metadata used by the Drlight media module.
  jellyfinWebhookPluginPackageTest = let
    package = pkgs.jellyfinWebhookPlugin;
  in
    if pkgs.stdenv.hostPlatform.isLinux
    then
      assert package.version == "22.0.0.0";
        pkgs.runCommand "test-jellyfin-webhook-plugin-package" {} ''
          test -f ${package}/Jellyfin.Plugin.Webhook.dll
          test -f ${package}/meta.json
          touch $out
        ''
    else
      pkgs.runCommand "test-jellyfin-webhook-plugin-package-skipped" {} ''
        echo "Skipped: Jellyfin Webhook plugin is available only on Linux"
        touch $out
      '';

  # Test that yaks (yx CLI, distributed TODO list) builds and its binary works
  yaksPackageTest =
    pkgs.runCommand "test-yaks-package"
    {
      nativeBuildInputs = [pkgs.yaks];
    }
    ''
      echo "=== Testing yaks package ==="

      if command -v yx > /dev/null 2>&1; then
        echo "  yx binary found: OK"
      else
        echo "  yx binary NOT FOUND!"
        exit 1
      fi

      if yx --help > /dev/null 2>&1; then
        echo "  yx --help exits successfully: OK"
      else
        echo "  yx --help failed!"
        exit 1
      fi

      echo "yaks package test passed"
      touch $out
    '';

  # Test that pi-coding-agent (pi CLI) builds and its binary works
  piCodingAgentPackageTest =
    pkgs.runCommand "test-pi-coding-agent-package"
    {
      nativeBuildInputs = [pkgs.pi-coding-agent pkgs.nodejs_22];
      buildInputs = [pkgs.nodejs_22];
    }
    ''
      echo "=== Testing pi-coding-agent package ==="

      if command -v pi > /dev/null 2>&1; then
        echo "  pi binary found: OK"
      else
        echo "  pi binary NOT FOUND!"
        exit 1
      fi

      pi_config_dir="$TMPDIR/pi-agent-config"
      mkdir -p "$pi_config_dir"
      if PI_CODING_AGENT_DIR="$pi_config_dir" PI_OFFLINE=1 pi --help > /dev/null 2>&1; then
        echo "  pi --help exits successfully: OK"
      else
        echo "  pi --help failed!"
        exit 1
      fi

      echo "pi-coding-agent package test passed"
      touch $out
    '';

  orcaServerPackageTest =
    pkgs.runCommand "test-orca-server-package"
    {nativeBuildInputs = [pkgs.orca-server pkgs.nodejs_24];}
    ''
      test "$(command -v orca-ide)" = "${pkgs.orca-server}/bin/orca-ide"
      orca-ide --version
      test -s "${pkgs.orca-server}/lib/orca-server/out/web/web-index.html"
      test -s "${pkgs.orca-server}/lib/orca-server/out/web/.orca-web-client-files.json"
      touch $out
    '';
}
