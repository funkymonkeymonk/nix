{
  description = "Will Weaver system setup flake";

  nixConfig = {
    extra-experimental-features = ["flakes" "nix-command"];
    extra-substituters = ["https://funkymonkeymonk.cachix.org"];
    extra-trusted-public-keys = ["funkymonkeymonk.cachix.org-1:SO7Wri4Z3GFCMY8IaX6u3okXKVX8qjMtxag2hwgG6uI="];
  };

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/78cc855faf4382e44b781c23bf9f456b924ef0e2";
    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-25.05";

    nix-darwin.url = "github:nix-darwin/nix-darwin/master";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs";

    determinate.url = "https://flakehub.com/f/DeterminateSystems/determinate/3";
    determinate.inputs.nixpkgs.follows = "nixpkgs";

    home-manager.url = "github:nix-community/home-manager/24e60be4c1e46ad242ef55631be1eabcb5f4065e";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    nix-homebrew.url = "github:zhaofengli/nix-homebrew";

    personal-skills.url = "github:funkymonkeymonk/skills";
    personal-skills.flake = false;

    opnix.url = "github:brizzbuzz/opnix";
    opnix.inputs.nixpkgs.follows = "nixpkgs";

    nix-openclaw.url = "github:openclaw/nix-openclaw/v2026.12.3";

    # devenv intentionally retains Cachix's tested rolling nixpkgs input.
    # It appears as `nixpkgs_2` in flake.lock because it is distinct from the
    # system's nixpkgs input; do not merge the two without checking devenv's
    # patch and compatibility requirements.
    devenv.url = "github:cachix/devenv/v2.4.0";

    # NEW: Takeout container infrastructure for automated installs
    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";

    # Hardware detection used by Devenv Machines. Pinned to the revision in
    # devenv.lock so flake and Machines builds evaluate the same facter module.
    nixos-facter-modules.url = "github:nix-community/nixos-facter-modules/139dcef4dfc97009629c445806f197883351ab4a";

    zellij-pane-tracker.url = "github:funkymonkeymonk/zellij-pane-tracker";

    # Bifrost AI Gateway - high-performance LLM gateway
    bifrost.url = "github:maximhq/bifrost?ref=transports/v2.6.0";
    bifrost.inputs.nixpkgs.follows = "nixpkgs";

    # OpenChamber web workspace for OpenCode. Pin the stable release so flake
    # and Machines builds evaluate the same source.
    openchamber.url = "github:openchamber/openchamber/v2.10.0";
    openchamber.inputs.nixpkgs.follows = "nixpkgs";

    # Pi plugins - extensions and skills for pi coding agent
    pi-plugins.url = "github:funkymonkeymonk/pi-plugins";
    # Flake-parts (incremental migration — used for testing infrastructure first)
    flake-parts.url = "github:hercules-ci/flake-parts";

    # nix-unit: Eval-time unit testing framework
    nix-unit.url = "github:nix-community/nix-unit";
    nix-unit.flake = false;
  };

  outputs = inputs @ {flake-parts, ...}:
    flake-parts.lib.mkFlake {inherit inputs;} {
      systems = ["aarch64-darwin" "x86_64-linux"];
      imports = [
        ./library/flake-module.nix
        ./library/outputs.nix
        ./library/machines/flake-parts.nix
      ];
      flake = {};
    };
}
