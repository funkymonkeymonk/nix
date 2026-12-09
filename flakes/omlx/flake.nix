{
  description = "oMLX packaged from upstream GitHub source (subflake)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = {
    nixpkgs,
    flake-utils,
  }:
    flake-utils.lib.eachDefaultSystem (system: let
      pkgs = import nixpkgs {inherit system;};
      omlx = pkgs.callPackage ./package.nix {};
    in {
      packages.default = omlx;
      packages.omlx = omlx;
      apps.default = {
        type = "app";
        program = "${omlx}/bin/omlx";
      };
    });
}
