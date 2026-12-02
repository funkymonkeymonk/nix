# Vector log shipper option tests
# Validates option defaults, custom values, and generated config for
# modules/services/vector/darwin.nix. Vector tails local launchd service
# logs (following this repo's /tmp/<service>(.error).log convention) and
# ships them to Loki.
{pkgs, ...}: let
  inherit (pkgs) lib;
  stubs = import ./stubs.nix {inherit pkgs;};

  vectorDefaults =
    (lib.evalModules {
      modules = stubs.vector;
    }).config.myConfig.vector;

  vectorCustom =
    (lib.evalModules {
      modules =
        stubs.vector
        ++ [
          {
            options.networking.hostName = lib.mkOption {
              type = lib.types.str;
              default = "Lydia";
            };
            config.myConfig.users = [{name = "monkey";}];
            config.networking.hostName = "Lydia";
            config.myConfig.vector = {
              enable = true;
              lokiPort = 3101;
            };
          }
        ];
    }).config;

  vectorGeneratedConfig = vectorCustom.myConfig.vector.generatedConfig;

  vectorRemoteDestination =
    (lib.evalModules {
      modules =
        stubs.vector
        ++ [
          {
            options.networking.hostName = lib.mkOption {
              type = lib.types.str;
              default = "Lydia";
            };
            config.myConfig.users = [{name = "monkey";}];
            config.networking.hostName = "Lydia";
            config.myConfig.vector = {
              enable = true;
              lokiPort = 3101;
            };
            config.myConfig.collector.destinationHostname = "drlight";
          }
        ];
    }).config;

  vectorRemoteConfig = vectorRemoteDestination.myConfig.vector.generatedConfig;

  vectorOmlxGlobs =
    (lib.evalModules {
      modules =
        stubs.vector
        ++ [
          {
            options.networking.hostName = lib.mkOption {
              type = lib.types.str;
              default = "MegamanX";
            };
            config.myConfig.users = [{name = "monkey";}];
            config.networking.hostName = "MegamanX";
            config.myConfig.vector = {
              enable = true;
              logGlobs = [
                "/tmp/*.log"
                "/Users/monkey/Library/Logs/omlx/*.log"
                "/Users/monkey/.omlx/logs/*.log"
              ];
            };
          }
        ];
    }).config;

  vectorOmlxConfig = vectorOmlxGlobs.myConfig.vector.generatedConfig;
in {
  vectorOptionsTest = pkgs.runCommand "test-vector-options" {} ''
    echo "=== Testing Vector Option Defaults ==="

    ${
      if !vectorDefaults.enable
      then ''echo "  enable default = false: OK"''
      else ''echo "  enable should default to false!"; exit 1''
    }

    ${
      if vectorDefaults.logGlobs == ["/tmp/*.log"]
      then ''echo "  logGlobs default = [ /tmp/*.log ]: OK"''
      else ''echo "  logGlobs should default to [ /tmp/*.log ]!"; exit 1''
    }

    echo "All Vector option defaults verified"
    touch $out
  '';

  vectorCustomOptionsTest = pkgs.runCommand "test-vector-custom-options" {} ''
    echo "=== Testing Vector Custom Options ==="

    ${
      if vectorCustom.myConfig.vector.enable
      then ''echo "  enable = true: OK"''
      else ''echo "  enable should be true!"; exit 1''
    }

    echo "All Vector custom options verified"
    touch $out
  '';

  # Verify the generated Vector config ships logs to the configured Loki
  # endpoint (collector hostname + configured Vector port).
  vectorRemoteDestinationTest = pkgs.runCommand "test-vector-remote-destination" {} ''
    echo "=== Testing Darwin Vector Remote Destination ==="

    CONFIG=${vectorRemoteConfig}

    if grep -q '"endpoint":"http://drlight:3101"' "$CONFIG"; then
      echo "  configured collector hostname routes logs to drlight:3101: OK"
    else
      echo "  FAIL: remote sink should target http://drlight:3101"; exit 1
    fi

    echo "All Vector remote destination tests passed"
    touch $out
  '';

  vectorGeneratedConfigTest = pkgs.runCommand "test-vector-generated-config" {} ''
    echo "=== Testing Vector Generated Config ==="

    CONFIG=${vectorGeneratedConfig}

    if grep -q '"endpoint":"http://localhost:3101"' "$CONFIG"; then
      echo "  loki sink endpoint uses localhost and the configured port (3101): OK"
    else
      echo "  FAIL: loki sink endpoint should be http://localhost:3101"; exit 1
    fi

    if grep -q '"include":\["/tmp/\*.log"\]' "$CONFIG"; then
      echo "  file source globs /tmp/*.log service logs: OK"
    else
      echo "  FAIL: file source should glob /tmp/*.log"; exit 1
    fi

    if grep -q '"host":"Lydia"' "$CONFIG"; then
      echo "  Loki sink uses the configured Darwin hostname as its host label: OK"
    else
      echo "  FAIL: Darwin Loki sink must emit the configured host label"; exit 1
    fi

    if grep -Fq '"compression":"gzip"' "$CONFIG"; then
      echo "  Loki sink compresses batches: OK"
    else
      echo "  FAIL: Loki sink must compress batches"; exit 1
    fi

    if grep -Fq '"max_bytes":262144' "$CONFIG"; then
      echo "  Loki sink caps batch size: OK"
    else
      echo "  FAIL: Loki sink must cap batch size"; exit 1
    fi

    if grep -Fq '"rate_limit_num":5' "$CONFIG"; then
      echo "  Loki sink rate limit is bounded: OK"
    else
      echo "  FAIL: Loki sink must bound its request rate"; exit 1
    fi

    if grep -Fq '"retry_attempts":10' "$CONFIG"; then
      echo "  Loki sink retries are bounded: OK"
    else
      echo "  FAIL: Loki sink must bound retries"; exit 1
    fi

    echo "All Vector generated config tests passed"
    touch $out
  '';

  vectorOmlxGlobsTest = pkgs.runCommand "test-vector-omlx-globs" {} ''
    echo "=== Testing Vector oMLX log globs ==="

    CONFIG=${vectorOmlxConfig}

    if grep -Fq '/Users/monkey/Library/Logs/omlx/*.log' "$CONFIG" \
      && grep -Fq '/Users/monkey/.omlx/logs/*.log' "$CONFIG"; then
      echo "  oMLX log globs reach the generated file source: OK"
    else
      echo "  FAIL: generated config must include both oMLX log globs"; exit 1
    fi

    echo "All Vector oMLX glob tests passed"
    touch $out
  '';
}
