# Per-Session OpenCode MicroVM Isolation on Drlight

**Status:** Proposed for review  
**Date:** 2026-12-02

## Intent

Run each OpenCode coding session in its own NVIDIA OpenShell MicroVM while keeping OpenChamber as the user-facing workspace on Drlight. The goal is to limit each agent's access to host credentials, OpenChamber state, and unrelated projects.

## Goals

- Give each OpenCode session a distinct OpenShell VM sandbox and OpenCode server.
- Keep OpenChamber on Drlight and preserve its current user-facing access path.
- Exchange project files without exposing host paths through VM bind mounts.
- Mediate sandbox network access through OpenShell policy.
- Keep secrets out of Nix source and the Nix store.
- Use a pinned, reproducible OpenShell runtime and workload image if implementation proceeds.
- Validate compatibility and capacity before changing or deploying Drlight.

## Non-goals

- Do not deploy or change Drlight system configuration during investigation or planning.
- Do not use one shared VM for multiple OpenCode sessions.
- Do not mount the host home directory, SSH keys, Git credentials, or OpenChamber state into a VM.
- Do not add a direct OpenCode server ingress to the LAN or tailnet.
- Do not assume OpenShell or OpenChamber compatibility that has not passed the feasibility gates below.
- Do not solve credentialed Git push/review workflows in the first implementation. Keep those actions outside the agent VM unless separately designed.

## Current State and Evidence

- Drlight runs OpenChamber and its managed OpenCode process. The OpenChamber service listens on `127.0.0.1:3001`.
- OpenChamber's documented `OPENCODE_HOST`, `OPENCODE_PORT`, and `OPENCODE_SKIP_START` settings select an external OpenCode server for the OpenChamber instance. They do not document per-session server selection.
- On 2026-10-03, an OpenChamber maintainer closed issue [#1626](https://github.com/openchamber/openchamber/issues/1626) in favor of isolated spaces. The maintainer says the main branch has Docker-backed spaces that OpenChamber creates and manages. OpenChamber copies code in and out instead of mounting host paths.
- OpenChamber's public roadmap still lists isolated workspaces as in progress. Before implementation, check the exact feature availability and lifecycle behavior in this repository's pinned revision.
- OpenShell's current MicroVM driver creates one VM per sandbox. Linux runs require KVM, and operators must opt in to the VM driver. OpenShell's documented Linux packages target Debian/Ubuntu and Fedora/RHEL, not NixOS.
- Drlight's recorded hardware facts show an x86_64 Intel Core i5-8500T with the `vmx` CPU feature and 15 GiB of physical memory. These facts do not confirm firmware virtualization, `/dev/kvm` access, or passing OpenShell kernel/runtime probes.
- OpenShell VMs have no network interface. OpenShell mediates their network traffic through the host supervisor.
- VM directory mounts use virtiofs. OpenShell warns that a compromised guest kernel can access gateway-user files beyond the configured mount source. The design therefore avoids VM bind mounts for project transfer.

## Approaches

1. **Selected primary path: adapt OpenChamber isolated spaces to OpenShell.** Use OpenChamber's per-space runtime lifecycle and project copy-in/copy-out model if the pinned upstream code supports a runtime extension or small maintainable integration. This reuses OpenChamber's session UI and avoids host-path mounts. OpenChamber still marks isolated spaces in progress. We have not verified OpenShell compatibility or per-session behavior.
2. **Fallback: per-session OpenShell broker/adapter.** Add a controller that creates one sandbox and OpenCode server per OpenChamber session. The controller records each mapping, routes HTTP and streaming requests, and cleans up the sandbox with the session. This meets the isolation target without upstream runtime support, but needs deeper OpenChamber integration or a maintained fork. Instance-wide external-server settings do not support this path.
3. **Rejected: one external OpenCode server or one shared VM.** OpenChamber can connect to one external server, but that does not give each session its own VM boundary. A shared VM would weaken the selected per-session isolation goal.
4. **Rejected: one OpenChamber instance per VM.** This fragments the workspace and multiplies service lifecycle and ingress management. It does not fit the goal of retaining one OpenChamber workspace.

## Proposed Design

Keep OpenChamber on Drlight. Add an OpenShell runtime integration at the isolated-space boundary, not by changing the current global external-server setting. Each coding session must map to exactly one OpenShell sandbox and one OpenCode server process.

```text
Browser / existing ingress
          |
          v
OpenChamber on Drlight
  session + isolated-space lifecycle
          |  create / status / stop / delete
          v
OpenShell gateway on Drlight
          |
          +-- session A -> MicroVM A -> OpenCode A
          +-- session B -> MicroVM B -> OpenCode B
          |
          +-- policy-mediated outbound network

Project sync: host workspace <-> per-session sandbox workspace
              explicit copy/upload/download; no VM bind mount
```

### Lifecycle and Routing

- On session creation, OpenChamber asks the runtime adapter to create an isolated space. The adapter creates a uniquely identified OpenShell sandbox and starts OpenCode as its long-running service.
- The adapter waits for sandbox and OpenCode readiness, then returns a session-scoped endpoint and authentication material through a protected channel. Do not persist secrets in Nix-generated files or logs.
- OpenChamber must route every OpenCode HTTP request, event stream, and session operation to that session's endpoint. Readiness, timeout, restart, and shutdown behavior must preserve the session-to-sandbox mapping.
- On session deletion, OpenChamber stops and deletes only that session's sandbox. Define restart and retention behavior. Define how OpenChamber reconciles a stopped or failed VM after either service restarts.
- Keep OpenCode endpoints private to the Drlight host and OpenShell gateway. Do not publish them through Caddy, Tailscale, or a public listener. Use OpenShell's service exposure or another supported local-only route only after verifying its access control and loopback behavior.

### Workspace and Data Handling

- Transfer workspace files explicitly rather than using a virtiofs bind mount. Define which files OpenChamber copies in and how it applies `.gitignore`. Define how it copies changes back without silently overwriting newer host files.
- Treat a sandbox workspace as session-specific. Do not let one session read another session's workspace by default.
- Do not copy host-level secrets, OpenChamber databases/settings, SSH agents, or global Git configuration into the sandbox.
- Preserve the host as the authority for review and push. The implementation must describe conflict handling, partial transfer recovery, and sandbox deletion behavior before enabling writable copy-back.
- Keep only the OpenCode configuration needed for the session. Move model/provider settings into an isolated configuration path or a deliberate sandbox-safe image. Do not mount the host OpenCode config wholesale.

### Network and Credentials

- Use the OpenShell MicroVM's host-supervised network path and a default-deny policy. Allow only the model gateway and explicitly required development destinations.
- Drlight currently configures OpenCode to use Bifrost on MegamanX. Confirm that the host supervisor can reach the required Bifrost address and that policy can allow that route without granting general LAN access.
- Do not pass provider API keys as ordinary sandbox environment variables. Prefer an OpenShell provider/credential mechanism that keeps the raw credential outside the workload, after confirming it supports the configured Bifrost flow.
- Keep the OpenCode server password separate from model credentials. Verify how OpenChamber supplies it to a per-session server and prevent it from appearing in logs or persistent session metadata.
- Validate all allowed network destinations and deny behavior before using real credentials.

### NixOS and Runtime Packaging

- Before implementation, check Drlight for firmware/KVM availability, `/dev/kvm` permissions, kernel Landlock/seccomp requirements, and OpenShell qualification probes. These checks must not change the host.
- Do not use the upstream installer to change the host outside Nix. Determine whether Nix can package a pinned OpenShell release, including the gateway, VM backend, trusted images, configuration, and service lifecycle.
- Do not adopt a third-party NixOS OpenShell module without reviewing its maintenance status, privilege requirements, and security boundary.
- The 15 GiB recorded memory is a capacity constraint, not a confirmed usable allocation. The plan must set per-VM vCPU and memory values and a maximum concurrent-session limit based on an observed workload test.

## Feasibility Gates

Implementation must stop at a gate and return for review if any required condition fails.

1. **OpenChamber extension gate:** At the pinned revision, confirm isolated spaces exist. Check whether each OpenCode session gets its own runtime, whether OpenChamber exposes create/stop/delete hooks, routes HTTP and event streams, and safely copies project files. If not, estimate an upstream contribution or broker fallback before choosing either.
2. **OpenShell on NixOS gate:** Show a pinned, declarative gateway/runtime build or a supportable packaging path. Confirm the VM driver, libkrun backend, guest image, and host dependencies run on Drlight's NixOS without an unreviewed installer or mutable host state.
3. **Host capability gate:** Verify KVM access and all OpenShell sandbox qualification probes on Drlight. CPU `vmx` alone is not sufficient evidence.
4. **Security gate:** Show per-session isolation, default-deny network behavior, no host credential/config mounts, no direct VM ingress, and safe workspace transfer. Resolve OpenCode endpoint authentication.
5. **Capacity gate:** Measure startup latency, memory and CPU use, disk consumption, and concurrent VM behavior. Set a conservative session limit and lifecycle policy.

## Success Criteria

- Two simultaneous OpenChamber sessions create two distinct OpenShell MicroVM sandboxes and two OpenCode servers.
- Each session's OpenCode traffic reaches only its mapped server, including streaming responses.
- A session cannot read another session's workspace, Drlight's host credentials, OpenChamber state, or unrelated project files.
- Project changes return to the correct host workspace with documented conflict and recovery behavior.
- Sandbox egress follows the reviewed OpenShell policy, and model requests reach the intended Bifrost service without exposing raw provider credentials to the agent.
- Session stop, deletion, OpenChamber restart, and gateway restart do not orphan sandboxes or silently delete unreturned changes.
- The NixOS service and package configuration is declarative, pinned, and validated without deployment as part of this design review.

## Unresolved for the Implementation Plan

- Whether the pinned OpenChamber isolated-spaces implementation has the required per-session lifecycle and runtime extension points.
- Whether Nix can package and operate the current OpenShell release reliably on Drlight.
- Whether OpenShell provider credentials support the existing Bifrost authentication model.
- Workspace copy-back policy for conflicting host edits and sandbox retention after sessions end.
- Initial VM sizing and the maximum number of concurrent sessions.

## References

- [OpenChamber isolated-workspaces roadmap](https://openchamber.dev/roadmap/)
- [OpenChamber issue #1626 and resolution](https://github.com/openchamber/openchamber/issues/1626)
- [OpenChamber OpenCode server integration](https://docs.openchamber.dev/opencode-server/)
- [OpenChamber environment variables](https://docs.openchamber.dev/environment/)
- [OpenShell sandbox runtimes](https://docs.nvidia.com/openshell/latest/how-it-works/sandboxes/runtimes/)
- [OpenShell sandbox management](https://docs.nvidia.com/openshell/latest/how-it-works/sandboxes/overview/)
- [OpenShell support matrix](https://docs.nvidia.com/openshell/latest/about/support-matrix/)
- [OpenShell installation](https://docs.nvidia.com/openshell/latest/about/installation/)
- [OpenShell NixOS integration request #1869](https://github.com/ai-openshell/openshell/issues/1869)
- Repository context: `machines/drlight/default.nix`, `flake.nix`, and `.machines/drlight/facter.json`.
