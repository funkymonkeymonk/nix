# SDD ledger — plan: docs/superpowers/plans/2026-12-03-drlight-media-outage-deferral.md

## Setup
- Workspace: existing Jujutsu workspace `fix-drlight-zfs-cycle`; rebased empty child onto `fix/drlight-opencode-lock@origin` (rebased OpenChamber stack atop Drlight ZFS cycle fix).
- Spec and plan read. Scope: Drlight only; do not query remote RPC during validation.
- Pre-flight: Task 1 produces Lidarr defer behavior and hourly retry timer; Task 4 later consumes the existing quota-guard RPC metric. Task 3 must make that metric represent RPC independently of quota probe for Task 4; aligned.

## Tasks
- Task 1: complete (Lidarr RPC unavailability skips only the client upsert; local roots, mapping, and auth continue. Hourly timer is conditional on the Lidarr Transmission integration.)
- Task 2: complete (staging RPC outages emit a safe deferred state, skip cleanup, and do not hide unrelated staging errors.)
- Task 3: complete (quota-probe and Transmission RPC health are independent; outage defers guard actions without resuming owned hashes.)
- Task 4: complete (dashboard stat shows fresh Drlight RPC health, maps 0/1 to Down/Up, and stale/missing data to Unknown.)
- Task 5: validation complete; deployment intentionally not run.
  - Focused checks: `nix build .#checks.x86_64-linux.media-app-api-reconciliation .#checks.x86_64-linux.drlight-ultra-media-space-guard .#checks.x86_64-linux.drlight-ultra-media-cleanup .#checks.x86_64-linux.nixos-grafana-ultra-download-stage-dashboard .#checks.x86_64-linux.media-center-archetype --no-link` → exit 0.
  - `devenv tasks run check:lint` → passed; `devenv tasks run test:eval` → passed; `devenv tasks run test:build-checks` → all checks passed.
  - `git diff --check` → passed.
  - Ruling: Skip Machines plan/apply and live verification — the accepted task scope is code delivery, and deploying would change Drlight outside this local review; the live Transmission dependency is explicitly out of bounds — cost if wrong: the change remains unverified against the live host until a separately authorized deployment.
- Final review: fresh whole-change review found no Critical/Important issues. One P2 finding (empty Transmission credentials misclassified as outage) fixed with `test_empty_transmission_credentials_fail_before_lidarr_outage_check` RED→GREEN.
- Post-review-fix validation: focused checks → exit 0; `devenv tasks run check:lint` → passed; `devenv tasks run test:eval` → passed; `devenv tasks run test:build-checks` → all checks passed; `git diff --check` → passed.
- Final review finding: empty Transmission username/password are now rejected by `transmission_fields()` before the RPC outage classification, so missing credentials are actionable and no RPC query is attempted.
