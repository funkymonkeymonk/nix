{
  inputs,
  libraryLib,
  catalog,
}: let
  observabilityInventory = import ./observability-inventory.nix {inherit catalog;};
  projectMachineModules = import ./modules.nix {inherit inputs catalog;};
  devenvMachines = (import ./devenv.nix {inherit inputs catalog;}).machines;
  lib = inputs.nixpkgs.lib;
  repoRoot = ../..;
  nixosMachines = lib.filterAttrs (_: machine: machine.kind == "nixos") catalog;
  darwinMachines = lib.filterAttrs (_: machine: machine.kind == "darwin") catalog;
  # Reproduce the Devenv Machines NixOS evaluator for machines that Devenv
  # deploys. This keeps the flake output (used by system.autoUpgrade) identical
  # to the system produced by `devenv machines apply`: the same machine module,
  # facter hardware detection, and Machines recovery/facts modules. Keep source
  # revision metadata in both projections for activation-time generation records.
  mkDevenvNixos = name: machine: let
    facterReport = repoRoot + "/.machines/${name}/facter.json";
    facterModules =
      if builtins.pathExists facterReport
      then [
        inputs.nixos-facter-modules.nixosModules.facter
        {facter.reportPath = facterReport;}
      ]
      else [];
  in
    inputs.nixpkgs.lib.nixosSystem {
      inherit (machine) system;
      specialArgs = {inherit inputs;};
      modules =
        [
          {nixpkgs.hostPlatform = machine.system;}
          inputs.disko.nixosModules.disko
          (import (inputs.devenv + "/src/modules/machines/recovery.nix"))
          (import (inputs.devenv + "/src/modules/machines/facts.nix"))
          devenvMachines.${name}.nixos
        ]
        ++ facterModules;
    };
  mkNixos = name: machine:
    if machine.devenvManaged or false
    then mkDevenvNixos name machine
    else if machine.builder == "mk-system"
    then
      libraryLib.mkNixosSystem {
        inherit inputs;
        inherit (machine) hostname system overrides extraSpecialArgs;
        modules = projectMachineModules {
          inherit machine;
          includeDisko = true;
        };
      }
    else
      inputs.nixpkgs.lib.nixosSystem {
        inherit (machine) system;
        modules = projectMachineModules {
          inherit machine;
          includeDisko = true;
        };
        specialArgs = machine.extraSpecialArgs;
      };
  mkDarwin = name: machine:
    if machine.devenvManaged or false
    then
      inputs.nix-darwin.lib.darwinSystem {
        inherit (machine) system;
        specialArgs = {inherit inputs;} // (machine.extraSpecialArgs or {}) // {self = inputs.self;};
        modules = [devenvMachines.${name}."nix-darwin"];
      }
    else
      libraryLib.mkDarwinSystem {
        inherit inputs;
        inherit (machine) hostname system overrides extraSpecialArgs;
        modules = [(observabilityInventory.machineModule machine)] ++ machine.modules;
      };
in {
  flake.nixosConfigurations = lib.mapAttrs mkNixos nixosMachines;
  flake.darwinConfigurations = lib.mapAttrs mkDarwin darwinMachines;
}
