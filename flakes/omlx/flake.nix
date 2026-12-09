{
  description = "oMLX packaged from upstream GitHub source (in-repo flake)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
  };

  outputs = inputs @ {flake-parts, ...}:
    flake-parts.lib.mkFlake {inherit inputs;} {
      systems = ["aarch64-darwin" "x86_64-darwin"];

      perSystem = {pkgs, ...}: let
        omlx = pkgs.callPackage ./package.nix {};
      in {
        packages = {
          default = omlx;
          inherit omlx;
        };
        apps.default = {
          type = "app";
          program = "${omlx}/bin/omlx";
        };
      };

      flake = {
        overlays.default = final: _prev: {
          omlx = final.callPackage ./package.nix {};
        };

        darwinModules = {
          default = ./darwin-module.nix;
          omlx = ./darwin-module.nix;
        };
      };
    };
}
