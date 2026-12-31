# Shared nixpkgs.config + base overlays for every Darwin/NixOS system
# built by this flake, whether through library/lib/mk-system.nix's
# mkDarwinSystem/mkNixosSystem helpers or a raw nix-darwin.lib.darwinSystem /
# nixpkgs.lib.nixosSystem call in flake.nix.
#
# Previously this same block (allowUnfree, permittedInsecurePackages,
# allowInsecurePredicate, and the stable/devenv/zellij-pane-tracker overlay
# list) was duplicated three times: once in flake.nix's `configuration`
# let-binding, and once each in mkDarwinSystem and mkNixosSystem. All three
# copies had drifted slightly (flake.nix's copy had two extra overlays
# and an allowUnfreePredicate not present in the other two).
#
# Usage: `(mkNixpkgsConfigModule {inherit inputs;})` as a module in a
# darwinSystem/nixosSystem modules list. Additional overlays can be appended
# by a caller with a normal `nixpkgs.overlays = [...]` module alongside this
# one; NixOS module merging concatenates overlay lists automatically.
{inputs}: let
  config = import ./nixpkgs-config-values.nix;
in
  _: {
    nixpkgs = {
      inherit config;
      overlays = [
        (final: _prev: {
          stable = import inputs.nixpkgs-stable {
            inherit (final) system config;
          };
        })
        # The Cachix devenv build currently discovers Homebrew OpenSSL on
        # Darwin. Use nixpkgs' native build there; retain Cachix's tested
        # devenv package on Linux.
        (final: prev: {
          devenv =
            if final.stdenv.hostPlatform.isDarwin
            then prev.devenv
            else inputs.devenv.packages.${final.stdenv.hostPlatform.system}.devenv;
        })
        # zellij-pane-tracker WASM plugin from its own flake
        (final: _prev: {
          zellij-pane-tracker = inputs.zellij-pane-tracker.packages.${final.stdenv.hostPlatform.system}.default;
        })
        # OpenClaw gateway package set (openclaw, openclawPackages, qmd, pnpm,
        # nodejs) from the nix-openclaw flake's overlay. Required by the
        # programs.openclaw module, which reads pkgs.openclawPackages.
        inputs.nix-openclaw.overlays.default
        (import ../../overlays {inherit inputs;})
      ];
    };
  }
