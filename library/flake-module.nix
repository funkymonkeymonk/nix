{inputs, ...}: let
  devenvOverlay = import ../overlays/devenv.nix {inherit inputs;};
  # openclaw flake provides the openclaw packages (pkgs.openclaw, pkgs.openclaw-gateway)
  nixOpenclawOverlay = inputs.nix-openclaw.overlays.default;
in {
  flake.nixosModules.library = {
    imports = [
      (import ../modules)
    ];
    nixpkgs.overlays = [devenvOverlay nixOpenclawOverlay];
  };

  flake.darwinModules.library = {
    imports = [
      (import ../modules)
    ];
    nixpkgs.overlays = [devenvOverlay nixOpenclawOverlay];
  };

  _module.args.libraryLib = import ./lib/mk-system.nix {lib = inputs.nixpkgs.lib;};
  _module.args.mkUser = import ./lib/mk-user.nix;
}
