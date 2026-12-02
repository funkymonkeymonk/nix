# Caddy Fixed-Output Hash Refresh Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make `flake:update` refresh Caddy's pinned `withPlugins` source hash when its generated source changes.

**Architecture:** Extend the existing explicit fixed-output hash manifest and updater to support a per-target end marker. Register Caddy's configured package and add a regression test proving edits stay inside the `withPlugins` block, while retaining existing targets' default behavior.

**Tech Stack:** Nix flakes, Bash, JSON manifest, Nix `runCommand` regression tests.

**Spec:** `docs/superpowers/specs/2026-11-29-caddy-fixed-output-hash-refresh-design.md`

## Global Constraints

- Keep `.github/fixed-output-hashes.json` as the explicit registry; do not auto-discover unrelated fixed-output sources.
- Register `nixosConfigurations.zero.config.services.caddy.package`, sourced from `modules/services/caddy/nixos.nix`, with start marker `caddyPackage = pkgs.caddy.withPlugins` and field `hash`.
- Bootstrap via `lib.fakeHash`, validate the reported derivation, update the hash, and rebuild to verify it.
- Existing manifest targets must keep their current behavior.
- Test that an unrelated later hash is not modified by refreshing Caddy.

## Review Focus

- **Caddy block boundary:** ensure the end marker stops at the `withPlugins` block's `};` and does not rewrite a later hash. Test in Task 1.
- **Existing target compatibility:** ensure targets without a custom end marker still scope and refresh as before. Test in Task 1.
- **Derivation mismatch safety:** ensure the existing expected-derivation check is preserved when adding the Caddy target. Existing mock test coverage is retained in Task 1.

---

### Task 1: Extend hash refresh for Caddy

**Files:**
- Modify: `scripts/refresh-fixed-output-hashes.sh`
- Modify: `.github/fixed-output-hashes.json`
- Modify: `tests/test-flake-update.nix`

**Interfaces:**
- Consumes: Existing target fields `name`, `buildTarget`, `file`, `start`, `field`, and optional `bootstrap` / `derivationPattern`.
- Produces: Optional manifest field `end` for target-specific edit bounds; a Caddy target invoking `.#nixosConfigurations.zero.config.services.caddy.package`.

- [ ] **Step 1: Add regression coverage for custom end markers**

Extend `flakeUpdateRefreshesFixedOutputHashesTest` with a Caddy-style fixture whose target has start marker `caddyPackage = pkgs.caddy.withPlugins`, end marker `};`, and field `hash`. Make the mock `nix` report a fixed-output mismatch for the expected Caddy derivation on the first build and succeed on the retry. Assert the hash within the Caddy block is refreshed and a later unrelated hash remains byte-for-byte unchanged. Retain assertions for existing targets without an end marker.

- [ ] **Step 2: Run the focused test and confirm it fails**

Run: `nix build .#checks.x86_64-linux.flake-update-refreshes-fixed-output-hashes --no-link`

Expected: FAIL because the updater does not yet use the Caddy `};` end marker to bound the field edit.

- [ ] **Step 3: Implement optional end-marker support**

In `scripts/refresh-fixed-output-hashes.sh`, read the optional end marker from each manifest target. Use the existing terminator when the field is absent; when present, use that target-specific marker for bootstrap and replacement edits. Ensure edits stop at the first matching end marker after the start marker.

- [ ] **Step 4: Register Caddy in the fixed-output hash manifest**

Add a target for `.#nixosConfigurations.zero.config.services.caddy.package`, file `modules/services/caddy/nixos.nix`, start marker `caddyPackage = pkgs.caddy.withPlugins`, end marker `};`, field `hash`, and bootstrap `lib.fakeHash`. Set the derivation pattern to match the generated Caddy source derivation name (`^caddy-src-with-plugins-.*$`).

- [ ] **Step 5: Run the focused test and confirm it passes**

Run: `nix build .#checks.x86_64-linux.flake-update-refreshes-fixed-output-hashes --no-link`

Expected: PASS, including successful hash replacement, successful retry, unchanged later hash, and preserved existing manifest-target behavior.

- [ ] **Step 6: Validate formatting and build checks**

Run: `devenv tasks run check:lint`

Expected: PASS.

Run: `devenv tasks run test:build-checks`

Expected: PASS, including the fixed-output refresh regression check.
