# OpenCode Per-Session MicroVM Tradeoffs

**Date:** 2026-12-02  
**Decision status:** Proposed for review

This document records the options and consequences for adding NVIDIA OpenShell MicroVM isolation to OpenCode sessions managed by OpenChamber on Drlight. The target is one VM per session. No system configuration changes or deployments are part of this investigation.

## Decision Summary

**Ruling:** Use OpenChamber's isolated-spaces runtime boundary as the first feasibility path, with a per-session OpenShell broker as a gated fallback. This best preserves one OpenChamber workspace while aiming for a distinct VM per session. The upstream isolated-spaces feature and its runtime hooks are not yet verified at the repository-pinned revision.

**Impact if wrong:** If the upstream feature cannot support an OpenShell runtime, a small integration effort may not be reusable. Stop at the feasibility gate before committing to a fork or replacing OpenChamber's session routing.

## Options

### A. Adapt OpenChamber Isolated Spaces to OpenShell — Selected Primary Path

OpenChamber's maintainer says isolated spaces in the main branch create and manage Docker-backed sandboxes and copy code in and out instead of mounting host paths. The public roadmap still labels isolated workspaces as in progress. Compatibility with OpenShell and one-space-per-session semantics remain unverified.

**Benefits**

- Reuses OpenChamber's workspace and session UI.
- Starts from the existing isolated-space lifecycle rather than replacing session routing.
- Copy-in/copy-out can avoid exposing host directories to the MicroVM through virtiofs.
- Keeps OpenShell sandbox creation behind a narrow runtime integration boundary.

**Costs and risks**

- Requires runtime hooks, session-specific OpenCode endpoints, and correct event-stream routing.
- Upstream behavior may change while isolated workspaces remain in progress.
- OpenShell's NixOS support and installation path need separate engineering work.
- File transfer introduces latency, conflict handling, and partial-copy recovery requirements.

**Reversal cost:** Moderate if the integration stays behind a runtime interface and stops at a local feasibility spike. High if it requires a long-lived fork or changes workspace persistence formats.

### B. Build a Per-Session Broker/Adapter — Fallback

Add a controller that creates one OpenShell sandbox and OpenCode server per session, then routes all OpenChamber traffic to the mapped server. This may require upstream OpenChamber changes or a maintained fork because the documented external-server environment variables are instance-wide.

**Benefits**

- Gives direct control over sandbox lifecycle, identity, routing, and cleanup.
- Can meet the per-session VM requirement even if isolated-space runtime hooks are insufficient.
- Can keep the existing OpenChamber instance and ingress.

**Costs and risks**

- Deep integration must cover API calls, event streams, authentication, retries, and session recovery.
- A custom broker or fork increases security and maintenance scope.
- A routing defect could send one session to another session's server.
- The broker must reconcile OpenChamber's session state with OpenShell sandboxes after failures and restarts.

**Reversal cost:** High after deployment because session state and runtime ownership would depend on the adapter. Keep this as a fallback only after a bounded feasibility test and design review.

### C. One Shared External OpenCode Server or Shared VM — Rejected

OpenChamber supports connecting to an external server, but its documented environment configuration is global to the OpenChamber instance. A shared server or VM would not give each session a separate VM boundary.

**Reason for rejection:** It conflicts with the selected requirement to isolate each session in its own MicroVM. Do not present a single-server pilot as meeting this goal.

### D. One OpenChamber Instance per VM — Rejected

Run a separate OpenChamber installation in each VM or sandbox.

**Benefits**

- Avoids routing multiple session backends through one OpenChamber instance.

**Costs and risks**

- Fragments the workspace and session list.
- Multiplies UI, ingress, authentication, and lifecycle management.
- OpenShell VMs have no guest network interface, so making each UI reachable requires additional service exposure and access-control design.

**Reason for rejection:** It works against the goal of retaining one OpenChamber workspace and adds operational complexity without a demonstrated need.

## Cross-Cutting Tradeoffs

### Workspace Transfer Versus Host Mounts

- **Copy-in/copy-out:** Limits host path exposure and fits OpenChamber's described isolated-spaces model. It adds transfer time and requires conflict detection, atomicity or recovery rules, and a clear point at which changes return to the host.
- **Virtiofs bind mount:** Gives immediate file visibility, but OpenShell warns that a compromised guest kernel may access files outside the configured source that the gateway user can access. The design excludes this option for project workspaces.

### MicroVM Versus Container Runtime

- **MicroVM:** Creates the requested VM boundary. It requires KVM and has different boot, disk, and memory costs. Operators must opt in to its driver and use VM-specific resource sizing. The VM has no network interface, so OpenShell's host supervisor controls egress and service access.
- **Docker isolated space:** May align more easily with OpenChamber's current runtime model, but it does not meet the selected MicroVM requirement. Do not use it as a production substitute without a new user decision.

### NixOS Packaging and Support

- OpenShell's current support matrix documents Linux packages for Debian/Ubuntu and Fedora/RHEL, while Drlight runs NixOS.
- A declarative Nix package/module can improve reproducibility, but it requires ownership of dependency packaging, runtime service setup, trusted image pinning, and upgrade validation.
- An imperative upstream install script would reduce initial packaging work but would not meet this repository's declarative configuration practice. It is not the proposed path.
- OpenShell closed its upstream NixOS module proposal in issue #1869 as not planned. Do not treat it as available support.

### Session Lifetime and Data Retention

- Keeping a VM after a session closes can preserve work, but it consumes disk and can leave stale code or credentials in its state.
- Prompt VM deletion limits retained state, but it risks losing changes that the system has not copied back.
- The implementation plan must define stop, restart, retention, deletion, and orphan cleanup behavior. This document selects no default destructive cleanup policy.

### Capacity

Drlight's recorded hardware facts show 15 GiB of physical memory and an Intel CPU with VT-x support. Firmware KVM access, current free memory, OpenShell qualification, startup cost, and realistic VM demand remain unknown. A concurrent-session limit must follow measurement, not CPU feature data alone.

## Reversal-Aware Implementation Rule

1. Start with read-only checks and a disposable compatibility spike. Do not change Drlight configuration.
2. Keep any adapter behind a narrow OpenChamber runtime interface.
3. Do not enable writable workspace copy-back until the design defines conflict and partial-failure handling.
4. Do not delete sandbox state automatically until the user approves retention and recovery behavior.
5. Stop and return for review if OpenChamber hooks, NixOS packaging, KVM probes, credential mediation, or isolation tests fail.

## Sources

- [OpenChamber issue #1626 and resolution](https://github.com/openchamber/openchamber/issues/1626)
- [OpenChamber roadmap](https://openchamber.dev/roadmap/)
- [OpenChamber OpenCode server integration](https://docs.openchamber.dev/opencode-server/)
- [OpenShell MicroVM runtime and mount constraints](https://docs.nvidia.com/openshell/latest/how-it-works/sandboxes/runtimes/)
- [OpenShell support matrix](https://docs.nvidia.com/openshell/latest/about/support-matrix/)
- [OpenShell installation](https://docs.nvidia.com/openshell/latest/about/installation/)
- [OpenShell NixOS integration request #1869](https://github.com/ai-openshell/openshell/issues/1869)
- Repository hardware evidence: `.machines/drlight/facter.json`.
