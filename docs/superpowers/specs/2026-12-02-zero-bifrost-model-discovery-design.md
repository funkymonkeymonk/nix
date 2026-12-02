# Zero Bifrost Model Discovery Design

## Intent

Zero should access models through MegamanX's authenticated Bifrost gateway and automatically see every model Bifrost exposes, including new oMLX models. Zero must not connect directly to the oMLX service.

## Goals and constraints

- Keep Zero's OpenCode provider pointed at Bifrost `http://megamanx:8081/v1` and its Zero-specific virtual key.
- Enable runtime model discovery from Bifrost `/v1/models` so new oMLX and OpenCode Go models appear without maintaining a static model list.
- Keep `opencode-go/gpt-6-luna` as Zero's default model.
- Keep Zero's Bifrost key authorized for both `omlx` and `opencode-go`; this is Bifrost upstream authorization, not direct oMLX access.
- Do not deploy Zero or change unrelated machine behavior.

## Approaches

1. Keep a static list of known models. Not selected: newly added oMLX models require manual Nix edits, contrary to the intent.
2. Use OpenCode's existing dynamic model-discovery integration against Bifrost `/v1/models`. **Selected:** reuses the repository's supported legacy provider discovery path and avoids maintaining model IDs in Zero's configuration.
3. Extend the Home Manager module to support discovery with V2 providers. Not selected: broadens shared module behavior unnecessarily when the legacy OpenAI-compatible provider already supports discovery.

## Design

Configure Zero's `megamanx-bifrost` OpenCode provider in the legacy format with `npm = "@ai-sdk/openai-compatible"` and `dynamicModels = true`, retaining its name, Bifrost endpoint, and Zero virtual-key reference. Remove its explicit per-model map; preserve the default model. Update tests to assert generated `/v1/models` discovery, the Bifrost-only client route, and both upstream permissions on Zero's key. Update the stale Tailscale policy test expectation and the LLM-stack reference text that describes Drlight's old Anthropic route.
