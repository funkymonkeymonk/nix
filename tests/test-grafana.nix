# Grafana tests for the native NixOS service and drlight observability host.
{
  pkgs,
  self ? null,
  ...
}: let
  inherit (pkgs) lib;
  stubs = import ./stubs.nix {inherit pkgs;};

  nixosGrafanaDefaults =
    (lib.evalModules {
      modules = stubs.nixosGrafana;
    }).config;

  nixosGrafanaEnabled =
    (lib.evalModules {
      modules =
        stubs.nixosGrafana
        ++ [
          {
            config.myConfig.grafana.enable = true;
            config.myConfig.prometheus.port = 9091;
            config.myConfig.loki.port = 3101;
          }
        ];
    }).config;

  nixosGrafanaDatasources = nixosGrafanaEnabled.services.grafana.provision.datasources.settings.datasources;
  findNixosGrafanaDatasource = name:
    lib.findFirst (datasource: datasource.name == name) null nixosGrafanaDatasources;
  nixosGrafanaDashboardPath =
    (builtins.head nixosGrafanaEnabled.services.grafana.provision.dashboards.settings.providers).options.path;
  nixosGrafanaAlertSettings = nixosGrafanaEnabled.services.grafana.provision.alerting.rules.settings;
  nixosGrafanaAlertRules =
    if nixosGrafanaAlertSettings == null
    then {}
    else nixosGrafanaAlertSettings;
  nixosGrafanaAlertRuleGroups = nixosGrafanaAlertRules.groups or [];
  nixosGrafanaAlertRule =
    lib.findFirst
    (rule: (rule.uid or "") == "ultra-media-sync-failure")
    {}
    (lib.concatMap (group: group.rules or []) nixosGrafanaAlertRuleGroups);
  nixosGrafanaAlertQuery =
    lib.findFirst
    (query: (query.refId or "") == "A")
    {}
    (nixosGrafanaAlertRule.data or []);
  ultraStageFailureExpr = ''sum(count_over_time({host="drlight",service="systemd",severity="err"} | json | UNIT="ultra-media-download-stage.service" | JOB_RESULT="failed" [5m]))'';

  nixosGrafanaSettings = nixosGrafanaEnabled.services.grafana.settings;
  nixosGrafanaAdminUser = nixosGrafanaSettings.security.admin_user or "";
  nixosGrafanaAdminPassword = nixosGrafanaSettings.security.admin_password or "";
  nixosGrafanaSecretKey = nixosGrafanaSettings.security.secret_key or "";
  nixosGrafanaPreStart = nixosGrafanaEnabled.systemd.services.grafana.preStart or "";
  nixosGrafanaSecrets = builtins.attrValues nixosGrafanaEnabled.myConfig.onepassword.secrets;
  nixosGrafanaUsernameSecretConfigured = lib.any (secret: secret.reference == "Grafana - Home/username" && secret.path == "/run/secrets/grafana-username" && secret.owner == "grafana" && secret.group == "grafana") nixosGrafanaSecrets;
  nixosGrafanaPasswordSecretConfigured = lib.any (secret: secret.reference == "Grafana - Home/password" && secret.path == "/run/secrets/grafana-password" && secret.owner == "grafana" && secret.group == "grafana") nixosGrafanaSecrets;

  nixosGrafanaArchetypeTest =
    if self == null
    then
      pkgs.runCommand "test-nixos-grafana-archetype-skipped" {} ''
        echo "Skipped: self not provided"
        touch $out
      ''
    else let
      drlight = self.nixosConfigurations.drlight.config;
      typeServer = self.nixosConfigurations.type-server.config;
      grafanaHost = drlight.services.caddy.virtualHosts."grafana.home.buildingbananas.com" or null;
      grafanaExecStart = drlight.systemd.services.grafana.serviceConfig.ExecStart;
      grafanaConfigFile = lib.last (lib.splitString " -config " grafanaExecStart);
      grafanaUnitRunsAsGrafana = drlight.systemd.services.grafana.serviceConfig.User == "grafana";
      darwinConfigurations = builtins.attrValues self.darwinConfigurations;
      grafanaAbsentFromDarwin = lib.all (machine: !(machine.config.launchd.daemons ? grafana) && !(machine.config.myConfig ? grafana)) darwinConfigurations;
    in
      pkgs.runCommand "test-nixos-grafana-archetype" {} ''
        echo "=== Testing Grafana archetype selection, ingress, and Darwin removal ==="

        ${
          if drlight.myConfig.grafana.enable && drlight.services.grafana.enable
          then ''echo "drlight type-observability enables native Grafana: OK"''
          else ''echo "FAIL: drlight type-observability must enable native Grafana"; exit 1''
        }

        ${
          if !(typeServer.services.grafana.enable or false)
          then ''echo "type-server does not run Grafana: OK"''
          else ''echo "FAIL: Grafana must stay disabled on type-server"; exit 1''
        }

        ${
          if grafanaHost != null && lib.hasInfix "reverse_proxy http://127.0.0.1:3000" (grafanaHost.extraConfig or "")
          then ''echo "grafana.home.buildingbananas.com proxies to loopback Grafana: OK"''
          else ''echo "FAIL: drlight Grafana Caddy host must proxy to http://127.0.0.1:3000"; exit 1''
        }

        ${
          if !(builtins.elem 3000 (drlight.networking.firewall.allowedTCPPorts or []))
          then ''echo "Grafana port 3000 is not opened directly in the host firewall: OK"''
          else ''echo "FAIL: Grafana port 3000 must remain loopback-only behind Caddy"; exit 1''
        }

        ${
          if grafanaAbsentFromDarwin
          then ''echo "Darwin configurations have no Grafana option or launchd service: OK"''
          else ''echo "FAIL: Darwin configurations must not contain Grafana"; exit 1''
        }

        ${
          if grafanaUnitRunsAsGrafana
          then ''echo "Grafana systemd unit runs as the file owner grafana: OK"''
          else ''echo "FAIL: Grafana must run as grafana so its secret key is owned by that service user"; exit 1''
        }

        GRAFANA_CONFIG=${grafanaConfigFile}
        for provider in '$__file{/run/secrets/grafana-username}' '$__file{/run/secrets/grafana-password}' '$__file{/var/lib/grafana/secret_key}'; do
          if grep -Fq "$provider" "$GRAFANA_CONFIG"; then
            echo "generated Grafana config contains runtime file provider $provider: OK"
          else
            echo "FAIL: generated Grafana config is missing runtime file provider $provider"; exit 1
          fi
        done

        echo "All NixOS Grafana archetype tests passed"
        touch $out
      '';
in {
  nixosGrafanaOptionsTest = pkgs.runCommand "test-nixos-grafana-options" {} ''
    echo "=== Testing NixOS Grafana default state ==="

    ${
      if !(nixosGrafanaDefaults.myConfig.grafana.enable or false)
      then ''echo "myConfig.grafana.enable defaults to false: OK"''
      else ''echo "FAIL: Grafana should default to disabled"; exit 1''
    }

    ${
      if !(nixosGrafanaDefaults.services.grafana.enable or false)
      then ''echo "services.grafana.enable defaults to false: OK"''
      else ''echo "FAIL: native Grafana service should default to disabled"; exit 1''
    }

    echo "NixOS Grafana default-state tests passed"
    touch $out
  '';

  nixosGrafanaServiceTest = pkgs.runCommand "test-nixos-grafana-service" {} ''
    echo "=== Testing native NixOS Grafana listener ==="

    ${
      if nixosGrafanaEnabled.services.grafana.enable
      then ''echo "services.grafana.enable = true when selected: OK"''
      else ''echo "FAIL: enabling myConfig.grafana must enable services.grafana"; exit 1''
    }

    ${
      if nixosGrafanaEnabled.services.grafana.settings.server.http_addr == "127.0.0.1"
      then ''echo "Grafana binds to loopback for Caddy proxying: OK"''
      else ''echo "FAIL: Grafana must bind to 127.0.0.1"; exit 1''
    }

    ${
      if nixosGrafanaEnabled.services.grafana.settings.server.http_port == 3000
      then ''echo "Grafana uses native services.grafana port 3000: OK"''
      else ''echo "FAIL: Grafana must listen on port 3000"; exit 1''
    }

    ${
      if !(builtins.elem 3000 (nixosGrafanaEnabled.networking.firewall.allowedTCPPorts or []))
      then ''echo "Grafana port 3000 is not directly exposed by the firewall: OK"''
      else ''echo "FAIL: Grafana port 3000 must not be opened directly"; exit 1''
    }

    echo "Native NixOS Grafana listener tests passed"
    touch $out
  '';

  nixosGrafanaDatasourcesTest = pkgs.runCommand "test-nixos-grafana-datasources" {} ''
    echo "=== Testing native NixOS Grafana datasources ==="

    ${
      if
        findNixosGrafanaDatasource "Prometheus"
        != null
        && (findNixosGrafanaDatasource "Prometheus").url == "http://127.0.0.1:9091"
      then ''echo "Prometheus datasource targets the local configured port 9091: OK"''
      else ''echo "FAIL: Prometheus datasource must target http://127.0.0.1:9091"; exit 1''
    }

    ${
      if
        findNixosGrafanaDatasource "Loki"
        != null
        && (findNixosGrafanaDatasource "Loki").url == "http://127.0.0.1:3101"
      then ''echo "Loki datasource targets the local configured port 3101: OK"''
      else ''echo "FAIL: Loki datasource must target http://127.0.0.1:3101"; exit 1''
    }

    ${
      if
        findNixosGrafanaDatasource "Loki"
        != null
        && ((findNixosGrafanaDatasource "Loki").uid or null) == "P8E80F9AEF21F6940"
      then ''echo "Loki datasource retains its existing persistent UID for alert rule references: OK"''
      else ''echo "FAIL: Loki datasource must retain UID P8E80F9AEF21F6940 for Grafana DB compatibility"; exit 1''
    }

    echo "Native NixOS Grafana datasource tests passed"
    touch $out
  '';

  nixosGrafanaDashboardTest =
    pkgs.runCommand "test-nixos-grafana-dashboard" {
      nativeBuildInputs = [pkgs.jq];
    } ''
      echo "=== Testing system-overview dashboard and central labels ==="

      DASHBOARD_DIR=${nixosGrafanaDashboardPath}
      DASHBOARD=$(find "$DASHBOARD_DIR" -type f -name 'system-overview.json' -print -quit)
      if [ -z "$DASHBOARD" ]; then
        echo "FAIL: Grafana must provision a system-overview dashboard JSON"; exit 1
      fi

      if jq -e '.title | contains("System Overview")' "$DASHBOARD" > /dev/null; then
        echo "system-overview dashboard is provisioned: OK"
      else
        echo "FAIL: provisioned dashboard title must identify System Overview"; exit 1
      fi

      PROMETHEUS_QUERY_COUNT=$(jq '[.. | objects | select(.datasource.type? == "prometheus") | .expr? // empty] | length' "$DASHBOARD")
      if [ "$PROMETHEUS_QUERY_COUNT" -ge 3 ] && \
         jq -e '[.. | objects | select(.datasource.type? == "prometheus") | .expr? // empty] | all(.[]; contains("job=\"node\""))' "$DASHBOARD" > /dev/null; then
        echo "Prometheus dashboard queries use the central node job label: OK"
      else
        echo "FAIL: system metrics queries must select the central job=\"node\" label"; exit 1
      fi

      if jq -e '[.. | objects | select(.datasource.type? == "loki") | .expr? // empty] | any(. == "{host=~\".+\"}")' "$DASHBOARD" > /dev/null; then
        echo 'Loki dashboard query uses the shared host selector {host=~".+"}: OK'
      else
        echo 'FAIL: log query must use the shared Loki selector {host=~".+"}'; exit 1
      fi

      if jq -e '[.. | objects | select(.datasource.type? == "loki") | .expr? // empty] | all(.[]; (contains("service") | not) and (contains("severity") | not))' "$DASHBOARD" > /dev/null; then
        echo "Loki dashboard query does not require platform-specific service/severity labels: OK"
      else
        echo "FAIL: log query must not require service or severity labels"; exit 1
      fi

      echo "System-overview dashboard tests passed"
      touch $out
    '';

  nixosGrafanaDownloadStageDashboardTest =
    pkgs.runCommand "test-nixos-grafana-ultra-download-stage-dashboard" {
      nativeBuildInputs = [pkgs.jq];
    } ''
      echo "=== Testing the Ultra media sync Grafana dashboard ==="

      DASHBOARD=${nixosGrafanaDashboardPath}/ultra-media-download-stage.json
      if [ ! -f "$DASHBOARD" ]; then
        echo "FAIL: Grafana must provision an Ultra media sync dashboard JSON"; exit 1
      fi

      if jq -e '.uid == "drlight-ultra-media-sync" and (.title | contains("Ultra Download Staging"))' "$DASHBOARD" > /dev/null; then
        echo "download-staging dashboard preserves its UID and has the new title: OK"
      else
        echo "FAIL: dashboard must use title Ultra Download Staging and retain UID drlight-ultra-media-sync"; exit 1
      fi

       if jq -e '[.panels[].id] | sort == [3, 4, 5, 6, 10, 11, 13, 14, 15, 16, 17, 18, 19, 20, 21]' "$DASHBOARD" > /dev/null; then
        echo "dashboard contains the manually selected compact panel set: OK"
      else
        echo "FAIL: dashboard panel set must match the manually selected compact layout"; exit 1
       fi

       if jq -e '[.panels[] | select(.title == "Transmission API health")] as $health | ($health | length) == 1 and ([$health[].targets[]?.expr] | any(contains("ultra_seedbox_download_guard_rpc_success") and contains("ultra_seedbox_download_guard_sample_timestamp_seconds") and contains("180"))) and ([$health[].fieldConfig.defaults.mappings[]?.options] | any(. == {"0":{"text":"Down","color":"red"},"1":{"text":"Up","color":"green"}})) and ([$health[].options.noValue] | any(. == "Unknown"))' "$DASHBOARD" > /dev/null; then
         echo "dashboard shows fresh Transmission RPC health and treats stale/missing data as unknown: OK"
       else
         echo "FAIL: dashboard must show RPC up/down only from a fresh check and map missing data to Unknown"; exit 1
       fi

       if jq -e '[.panels[] | select(.title == "Current media sync queue") | .targets[]?.expr] | any(contains("ultra_media_sync_torrent_imported")) and any(contains("ultra_media_sync_torrent_jellyfin")) and any(contains("ultra_media_sync_torrent_eta_seconds"))' "$DASHBOARD" > /dev/null; then
         echo "dashboard displays import, Jellyfin, and ETA queue metrics: OK"
       else
         echo "FAIL: dashboard must display import, Jellyfin, and ETA queue metrics"; exit 1
       fi

       if jq -e '[.panels[] | select(.title == "Current media sync queue") | .fieldConfig.defaults.mappings[]?.options] | any(. == {"-1":{"text":"Unknown"},"0":{"text":"No"},"1":{"text":"Yes"}})' "$DASHBOARD" > /dev/null; then
         echo "dashboard maps status gauges to Yes, No, and Unknown: OK"
       else
         echo "FAIL: dashboard must map status gauges to Yes, No, and Unknown"; exit 1
       fi

      if jq -e '[.panels[].targets[]? | select(.datasource.type? == "loki") | .expr] | any(contains("ultra-media-download-stage-start"))' "$DASHBOARD" > /dev/null; then
        echo "dashboard includes the rsync job logs: OK"
      else
        echo "FAIL: dashboard must show the rsync job logs"; exit 1
      fi

      if jq -e '[.panels[].targets[]? | select(.datasource.type? == "loki") | .expr] | any(contains("staging_progress") and contains("ultra-media-download-stage-start"))' "$DASHBOARD" > /dev/null; then
        echo "dashboard queries staging progress events from Loki: OK"
      else
        echo "FAIL: dashboard must query staging progress events"; exit 1
      fi

      if jq -e '[.panels[].targets[]? | select(.datasource.type? == "loki") | .expr] | any(contains("line_format") and contains("message") and contains("staging_progress"))' "$DASHBOARD" > /dev/null; then
        echo "dashboard parses nested worker JSON messages: OK"
      else
        echo "FAIL: dashboard must parse worker JSON from journald message fields"; exit 1
      fi

      if jq -e '[.panels[] | select(.title == "Sync time behind history") | .targets[]?.expr] | any(contains("max(last_over_time") and contains("unwrap time_behind_seconds"))' "$DASHBOARD" > /dev/null; then
        echo "dashboard aggregates sync-age history across Loki streams: OK"
      else
        echo "FAIL: dashboard must aggregate sync-age history across Loki streams"; exit 1
      fi

      if jq -e '[.panels[].targets[]? | select(.datasource.type? == "loki") | .expr] | all(.[]; (contains("ultra-media-cleanup-start") | not))' "$DASHBOARD" > /dev/null; then
        echo "dashboard no longer queries a separate cleanup worker: OK"
      else
        echo "FAIL: dashboard must not query the removed cleanup service label"; exit 1
      fi

      if jq -e '[.panels[].targets[]? | select(.datasource.type? == "loki") | .datasource.uid] | length >= 3 and all(. == "P8E80F9AEF21F6940")' "$DASHBOARD" > /dev/null; then
        echo "dashboard panels reference the persistent Loki datasource UID: OK"
      else
        echo "FAIL: dashboard Loki panels must reference the persistent datasource UID"; exit 1
      fi

      if jq -e '[.panels[].targets[]? | select(.datasource.type? == "loki") | .expr] | any(contains("ultra-media-download-stage.service") and contains("JOB_RESULT"))' "$DASHBOARD" > /dev/null; then
        echo "dashboard includes systemd run status events: OK"
      else
        echo "FAIL: dashboard must show systemd run status events"; exit 1
      fi

      if jq -e '[.panels[].targets[]? | select(.datasource.type? == "prometheus") | .expr] | any(contains("mountpoint=\"/srv/media\"") and contains("drlight:9100"))' "$DASHBOARD" > /dev/null; then
        echo "dashboard includes the drlight media-pool capacity metrics: OK"
      else
        echo "FAIL: dashboard must show /srv/media capacity from drlight node metrics"; exit 1
      fi

      if jq -e '[.panels[] | select(.title == "Oldest unstaged completion age" or .title == "Sync time behind history") | .targets[]?.expr] | all(contains("event=\"staging_progress\"") and contains("unwrap time_behind_seconds"))' "$DASHBOARD" > /dev/null; then
        echo "sync time panels restrict unwrapped values to staging progress events: OK"
      else
        echo "FAIL: sync time panels must filter to staging_progress before unwrapping time_behind_seconds"; exit 1
      fi

      if jq -e '[.panels[] | select(.title == "Remote seedbox disk usage") | .targets[]? | select(.datasource.type? == "prometheus") | .expr] | any(contains("ultra_seedbox_storage_used_bytes") and contains("drlight:9100"))' "$DASHBOARD" > /dev/null; then
        echo "dashboard graphs account-level Ultra storage metrics: OK"
      else
        echo "FAIL: dashboard must graph remote seedbox account storage"; exit 1
      fi

      if jq -e '[.panels[] | select(.title == "Remote seedbox disk usage") | .fieldConfig.defaults.thresholds.steps[]?.value] | any(. == 3000000000000)' "$DASHBOARD" > /dev/null; then
        echo "dashboard marks the 3 TB warning threshold: OK"
      else
        echo "FAIL: remote disk dashboard must mark the 3 TB warning threshold"; exit 1
      fi

      if jq -e '[.panels[] | select(.title == "Quota guard live usage") | .targets[]? | select(.datasource.type? == "prometheus") | .expr] | any(contains("ultra_seedbox_download_guard_used_bytes") and contains("drlight:9100"))' "$DASHBOARD" > /dev/null; then
        echo "dashboard graphs the guard's live account quota sample: OK"
      else
        echo "FAIL: dashboard must graph the guard's live quota metric"; exit 1
      fi

      if jq -e '[.panels[] | select(.title == "Quota guard live usage") | .fieldConfig.defaults.thresholds.steps[]?.value] | any(. == 3500000000000) and any(. == 3800000000000)' "$DASHBOARD" > /dev/null; then
        echo "live quota panel marks the 3.5 TB resume and 3.8 TB pause thresholds: OK"
      else
        echo "FAIL: live quota panel must mark both guard thresholds"; exit 1
      fi

      if jq -e '[.panels[] | select(.title == "Quota guard state") | .targets[]?.expr] | any(contains("ultra_seedbox_download_guard_active"))' "$DASHBOARD" > /dev/null; then
        echo "dashboard shows whether downloads are held for seeding: OK"
      else
        echo "FAIL: dashboard must show current quota guard state"; exit 1
      fi

      if jq -e '[.panels[] | select(.title == "Guard-paused torrents") | .targets[]?.expr] | any(contains("ultra_seedbox_download_guard_paused_torrents"))' "$DASHBOARD" > /dev/null; then
        echo "dashboard shows the number of guard-paused downloads: OK"
      else
        echo "FAIL: dashboard must show the guard-paused torrent count"; exit 1
      fi

      if jq -e '[.panels[] | select(.title == "Quota guard activity (7d)") | .targets[]?.expr] as $exprs | any($exprs[]; contains("ultra_seedbox_download_guard_pauses_total")) and any($exprs[]; contains("ultra_seedbox_download_guard_resumes_total")) and any($exprs[]; contains("ultra_seedbox_download_guard_probe_failures_total")) and any($exprs[]; contains("ultra_seedbox_download_guard_rpc_failures_total"))' "$DASHBOARD" > /dev/null; then
        echo "dashboard exposes weekly pause, resume, and failure totals: OK"
      else
        echo "FAIL: dashboard must expose weekly guard activity totals"; exit 1
      fi

      if jq -e '[.panels[] | select(.title | startswith("Quota guard") or startswith("Guard-paused")) | .targets[]?.expr] | all(contains("torrent_id") | not) and all(contains("hash") | not)' "$DASHBOARD" > /dev/null; then
        echo "quota guard panels contain aggregate metrics only: OK"
      else
        echo "FAIL: quota guard panels must not expose torrent identities"; exit 1
      fi

      if jq -e '[.panels[].targets[]? | select(.datasource.type? == "prometheus") | .expr] as $exprs | any($exprs[]; contains("ultra_media_sync_torrents_published") and contains("drlight:9100")) and any($exprs[]; contains("ultra_media_sync_torrents_total") and contains("drlight:9100"))' "$DASHBOARD" > /dev/null; then
        echo "dashboard shows live sync queue progress: OK"
      else
        echo "FAIL: dashboard must show live sync queue progress"; exit 1
      fi

      if jq -e '[.panels[] | select(.title == "Torrent queue: size, remaining, ETA")] | length == 0' "$DASHBOARD" > /dev/null; then
        echo "dashboard omits the manually removed per-torrent queue table: OK"
      else
        echo "FAIL: dashboard must omit the manually removed per-torrent queue table"; exit 1
      fi

      echo "Ultra download staging dashboard tests passed"
      touch $out
    '';

  nixosGrafanaAlertingTest = pkgs.runCommand "test-nixos-grafana-ultra-download-stage-alerting" {} ''
    echo "=== Testing provisioned Grafana alert for Ultra media sync failures ==="

    ${
      if
        (nixosGrafanaAlertRule.uid or null)
        == "ultra-media-sync-failure"
        && (nixosGrafanaAlertRule.title or null) == "Ultra sync and cleanup failed"
        && (nixosGrafanaAlertRule.condition or null) == "A"
      then ''echo "Grafana provisions the stable unified Ultra sync/cleanup failure rule: OK"''
      else ''echo "FAIL: Grafana must provision the unified Ultra sync/cleanup failure alert rule"; exit 1''
    }

    ${
      if
        (nixosGrafanaAlertQuery.datasourceUid or null)
        == "P8E80F9AEF21F6940"
        && (nixosGrafanaAlertQuery.model.datasource.uid or null) == "P8E80F9AEF21F6940"
        && (nixosGrafanaAlertQuery.model.expr or "") == ultraStageFailureExpr
        && (nixosGrafanaAlertQuery.model.queryType or null) == "instant"
      then ''echo "alert evaluates the exact five-minute Loki systemd failure query: OK"''
      else ''echo "FAIL: alert must query Loki for failed ultra-media-download-stage.service runs"; exit 1''
    }

    ${
      if
        builtins.any (group: (group.interval or null) == "1m" && builtins.elem nixosGrafanaAlertRule (group.rules or [])) nixosGrafanaAlertRuleGroups
        && (nixosGrafanaAlertRule.for or null) == "0s"
      then ''echo "alert is evaluated every minute with no additional pending delay: OK"''
      else ''echo "FAIL: alert must evaluate every minute and fire without a pending delay"; exit 1''
    }

    echo "Ultra download staging alerting tests passed"
    touch $out
  '';

  nixosGrafanaSecretsTest = pkgs.runCommand "test-nixos-grafana-secrets" {} ''
    echo "=== Testing runtime Grafana credentials and secret key ==="

    ${
      if nixosGrafanaUsernameSecretConfigured && nixosGrafanaPasswordSecretConfigured
      then ''echo "exact unqualified Grafana opnix references map to Grafana-owned runtime secret files: OK"''
      else ''echo "FAIL: Grafana - Home/username and Grafana - Home/password must map to their exact /run/secrets paths with Grafana ownership"; exit 1''
    }

    ${
      if
        nixosGrafanaAdminUser
        == "$__file{/run/secrets/grafana-username}"
        && nixosGrafanaAdminPassword == "$__file{/run/secrets/grafana-password}"
      then ''echo "Grafana credentials use exact runtime file providers, not embedded values: OK"''
      else ''echo "FAIL: Grafana settings must use the exact /run/secrets username and password file providers"; exit 1''
    }

    ${
      if
        !(lib.hasInfix "/nix/store" nixosGrafanaAdminUser)
        && !(lib.hasInfix "/nix/store" nixosGrafanaAdminPassword)
      then ''echo "Grafana credential providers exclude /nix/store paths: OK"''
      else ''echo "FAIL: Grafana credential providers must not reference /nix/store"; exit 1''
    }

    ${
      if nixosGrafanaSecretKey == "$__file{/var/lib/grafana/secret_key}"
      then ''echo "Grafana secret_key uses the persistent runtime file provider: OK"''
      else ''echo "FAIL: Grafana security.secret_key must use $__file{/var/lib/grafana/secret_key}"; exit 1''
    }

    ${
      if
        lib.hasInfix "if [ ! -e /var/lib/grafana/secret_key ]" nixosGrafanaPreStart
        && lib.hasInfix "openssl" nixosGrafanaPreStart
        && lib.hasInfix "chmod 0600" nixosGrafanaPreStart
        && lib.hasInfix "mv" nixosGrafanaPreStart
      then ''echo "service startup creates a cryptographically random persistent key once with restrictive permissions: OK"''
      else ''echo "FAIL: Grafana startup must create a persistent random key only when absent and set restrictive permissions"; exit 1''
    }

    echo "NixOS Grafana runtime secret tests passed"
    touch $out
  '';

  inherit nixosGrafanaArchetypeTest;
}
