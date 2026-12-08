# Automated Nix Garbage Collection and Lydia Machines Alignment Design

## Intent

Automate cleanup so unused Nix store paths do not accumulate into large manual cleanups. Retain stable NixOS generations as rollback points. Align Lydia's canonical configuration with its Devenv Machines deployment.

## Goals

- Enable NixOS pressure-triggered GC for unreachable paths.
- Add a buffered NixOS system-generation retention job that runs only after the current generation has been active for 48 hours.
- After the initial seed, keep the current generation and the 2nd–5th oldest generations in the current profile list. This preserves four checkpoints while evicting the oldest checkpoint as the queue advances.
- Seed the first run by retaining the current generation and four most recent existing generations.
- Record generation, activation time, flake target, source revision when available, and system store path in activation metadata.
- Configure Determinate Nixd's automatic disk-pressure garbage collector on Darwin through the flake.
- Convert Lydia's canonical nix-darwin flake output to use the Devenv Machines projection, matching the NixOS pattern already used by `drlight`.
- Preserve `system:gc` as the existing manual cleanup task without changing its behavior.

## Non-goals and anti-goals

- Do not delete the current system generation or the four retained stable checkpoints.
- Do not add a second scheduled or pressure-based collector on Darwin.
- Do not convert other machines to Devenv-managed canonical outputs in this change.
- Do not deploy or switch any host as part of this configuration change.

## Approaches

1. **Pressure-based store GC plus buffered generation retention (selected):** Configure Nix `min-free` and `max-free` for unreachable paths. Use a daily systemd job to prune the system profile after the current generation reaches 48 hours. Keep the current generation and four recent stable checkpoints. Configure Determinate Nixd for Darwin. This separates store-pressure response from rollback-history retention.
2. **Age-only generation cleanup:** Use `--delete-older-than` on a fixed schedule. Frequent updates can retain many generations. This option does not set a bound on the checkpoint queue.
3. **Custom launchd pressure job on Darwin:** Check available space on a schedule and invoke GC below a threshold. This duplicates Determinate Nixd's collector.

## Generation retention policy

Interpret the NixOS system profile's generations in oldest-to-newest order. The retention job runs daily. It prunes only after the active generation has run for at least 48 hours.

On its first run, retain the current generation and the four most recent existing generations. On later runs, retain the current generation and positions 2–5 in the oldest-to-newest list. Remove the other system-profile generations. After each successful prune, the retained five generations form the buffer. A new generation must run for 48 hours before the queue advances and evicts its oldest checkpoint.

Position-based retention assumes the active generation is newest. Skip pruning after a rollback when the active generation is not the newest profile generation. Record the generation number, activation time, flake target, `system.configurationRevision` when available, and system toplevel store path in activation metadata.

## Design

On NixOS, set `nix.settings.min-free` and `max-free` to collect unreachable store paths when disk space is low. Start with a minimum free-space threshold of 10 GiB and a target of 20 GiB. Add a systemd timer and service to prune only the system profile. Run normal GC after pruning.

Preserve revision metadata in Devenv-managed system projections. On Darwin, add and import the Determinate module. Set its garbage collector strategy to `automatic`. Do not configure nix-darwin's built-in GC because `nix.enable = false`.

Extend the canonical Devenv-managed projection to Darwin and mark Lydia as managed. Its canonical flake configuration must use the same projection as Machines. Leave the `system:gc` devenv task unchanged. Convert other machines when the user makes them self-updating.

## Constraints and open implementation details

- Follow the repository's Nix flake and module conventions and pin the Determinate input in `flake.lock`.
- Verify the exact Determinate module output and option names against the locked input before implementation.
- Keep generated machine metadata and `system.configurationRevision` valid for Devenv-managed NixOS and Darwin outputs.
- Validate with lint, build checks, and configuration evaluation. Do not deploy or switch any host.
