# Top-level module entry point
# Import this from any host configuration to get all common modules + roles.
# Platform-specific modules (os/darwin.nix, os/nixos.nix, services) are still
# imported separately by each host since they depend on the platform.
{inputs, ...}: {
  imports = [
    # Core and common
    ./common/core.nix
    ./common/options.nix
    ./common/users.nix
    ./common/shell.nix
    ./common/onepassword.nix
    ./common/cachix.nix
    ./common/motd.nix
    ./common/llm-client.nix
    ./common/charm.nix
    ./common/syncthing.nix
    ./common/zellij.nix
    ./common/obsidian.nix
    ./common/agent-user.nix
    ./common/skills.nix
    ./common/email-agent.nix
    ./common/email-backup.nix
    ./common/opencode.nix
    ./common/claude-code.nix
    ./common/pi.nix
    ./common/service-registry.nix

    # Home-manager shared settings
    ./home-manager

    # OpenClaw gateway configuration (darwin module adds it to home-manager.sharedModules)
    inputs.nix-openclaw.darwinModules.openclaw

    # Role modules (each gated by myConfig.roles.<name>.enable)
    ./roles
  ];
}
