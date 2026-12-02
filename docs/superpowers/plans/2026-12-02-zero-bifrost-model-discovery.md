# Zero Bifrost Model Discovery Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let Zero automatically discover all models available through MegamanX Bifrost, including oMLX models, without a direct oMLX connection.

**Architecture:** Keep Zero's OpenCode requests routed through Bifrost `/v1` using the Zero virtual key. Switch the provider to the repository's legacy OpenAI-compatible provider format, which supports runtime model discovery; Bifrost enforces access to `omlx` and `opencode-go` upstreams.

**Tech Stack:** NixOS machine catalog/configuration, Home Manager OpenCode configuration, Nix evaluation and generated-config tests.

**Spec:** `docs/superpowers/specs/2026-12-02-zero-bifrost-model-discovery-design.md`

## Global Constraints

- Zero uses `http://megamanx:8081/v1`, not the oMLX host/service directly.
- Zero's default remains `megamanx-bifrost/opencode-go/gpt-6-luna`.
- The Zero Bifrost virtual key authorizes `omlx` and `opencode-go` upstreams.
- Do not deploy Zero or change unrelated machine behavior.

## Review Focus

- Dynamic discovery is emitted in generated OpenCode settings, including `/v1/models` and Bifrost model formatting — assert discovery enabled and its endpoint/format.
- Zero's client stays Bifrost-only and keeps its dedicated credential — assert provider URL/key and that the static model list is absent.
- Bifrost authorization matches the intent and generated provider configs — assert both `omlx` and `opencode-go` are allowed for the Zero key.
- Documentation does not claim Drlight still uses the former Anthropic route — update the obsolete statement.

---

### Task 1: Configure dynamic Bifrost discovery for Zero

**Files:**
- Modify: `machines/zero/default.nix`
- Modify: `tests/test-zero.nix`
- Modify: `tests/test-tailscale-config.nix`
- Modify: `tests/test-lydia-migration.nix` only if its assertion needs stronger/clearer expectations
- Modify: `tests/test-bifrost.nix` only if fixture/schema assertions need updating
- Modify: `docs/reference/llm-stack.md`

**Interfaces:**
- Consumes: `myConfig.opencode.providers.megamanx-bifrost` and `myConfig.bifrost.auth.additionalVirtualKeys.zero.providers`.
- Produces: OpenCode settings with Bifrost provider `npm = "@ai-sdk/openai-compatible"`, dynamic `/v1/models` discovery in Bifrost format, Bifrost URL and Zero credential, and no static model map; Bifrost Zero key allows `omlx` and `opencode-go`.

- [ ] **Step 1: Add failing regression assertions**

In `tests/test-zero.nix`, assert the Zero provider uses `npm = "@ai-sdk/openai-compatible"`, `dynamicModels = true`, retains `model = "megamanx-bifrost/opencode-go/gpt-6-luna"`, and has no explicit `models.` entries under the provider. In `tests/test-tailscale-config.nix`, change the expected Zero provider list to exactly `["omlx" "opencode-go"]`.

- [ ] **Step 2: Run focused checks and verify expected failures**

Run `nix build .#checks.x86_64-linux.zero-cloud-only-config --no-link --impure -L` and `nix build .#checks.x86_64-linux.tailscale-enrollment-policy --no-link --impure -L`. Expected: Zero check fails because its current V2/static provider does not assert dynamic discovery; Tailscale policy fails because the catalog already allows `omlx` and the test still expects only `opencode-go`.

- [ ] **Step 3: Implement provider discovery and synchronize authorization expectation**

In `machines/zero/default.nix`, replace `package` with `npm = "@ai-sdk/openai-compatible"`, add `dynamicModels = true`, and remove all explicit `models.*` entries, preserving provider name, endpoint, credential, and default model. Keep the catalog's `zero.providers = ["omlx" "opencode-go"]`; do not grant any direct host/service access.

- [ ] **Step 4: Update documentation**

In `docs/reference/llm-stack.md`, replace the obsolete Drlight `/anthropic/v1` routing claim with the current OpenAI-compatible `/v1` route, and describe Zero's Bifrost model discovery through the authenticated virtual key without implying direct oMLX access.

- [ ] **Step 5: Strengthen Bifrost generated-config authorization assertions**

In `tests/test-bifrost.nix`, retain the fixture that configures both providers and assert the emitted Zero virtual key has both provider configs. This verifies `omlx` is authorized through Bifrost, not a direct Zero-to-oMLX route.

- [ ] **Step 6: Run focused verification and lint**

Run the Zero config and Tailscale policy checks from Step 2, `nix build .#checks.x86_64-linux.bifrost-network-auth --no-link --impure -L`, and `devenv tasks run check:lint`. Expected: all pass.

- [ ] **Step 7: Run repository build checks**

Run `devenv tasks run test:build-checks`. Expected: pass. Do not deploy.
