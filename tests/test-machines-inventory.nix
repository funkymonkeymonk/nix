{
  pkgs,
  self,
  inputs,
  ...
}: let
  lib = pkgs.lib;
  catalog = import ../library/machines/catalog.nix {inherit inputs;};
  flakeLock = builtins.fromJSON (builtins.readFile ../flake.lock);
  devenvLock = builtins.fromJSON (builtins.readFile ../devenv.lock);
  flakeNixpkgsRev = flakeLock.nodes.${flakeLock.nodes.root.inputs.nixpkgs}.locked.rev;
  devenvNixpkgsRev = devenvLock.nodes.${devenvLock.nodes.root.inputs.nixpkgs}.locked.rev;
  projectMachineModules = import ../library/machines/modules.nix {inherit inputs;};
  catalogNixos = lib.filterAttrs (_: machine: machine.kind == "nixos") catalog;
  catalogDarwin = lib.filterAttrs (_: machine: machine.kind == "darwin") catalog;
  catalogNames = builtins.attrNames catalog;
  machineConfigNames = ["drlight" "type-desktop" "type-nas" "type-server-arm" "wweaver" "zero"];
  machineConfigPaths = map (name: ../. + "/machines/${name}/default.nix") machineConfigNames;
  drlightFacterReport = builtins.fromJSON (builtins.readFile ../.machines/drlight/facter.json);
  hasKeyRecursive = key: value:
    if builtins.isAttrs value
    then builtins.hasAttr key value || builtins.any (hasKeyRecursive key) (builtins.attrValues value)
    else if builtins.isList value
    then builtins.any (hasKeyRecursive key) value
    else false;
  hasDriverModules = devices: builtins.any (device: (device.driver_modules or []) != []) devices;
  hasNamedNetworkInterface =
    builtins.any
    (interface: (interface.unix_device_names or []) != [])
    (drlightFacterReport.hardware.network_interface or []);
  legacyMachineConfigPaths = map (path: ../. + path) [
    "/hosts/darwin-server"
    "/hosts/megamanx"
    "/machines/darwin-server"
    "/machines/megamanx"
    "/hosts/wweaver"
    "/targets/drlight"
    "/targets/type-desktop"
    "/targets/type-nas"
    "/targets/type-server-arm"
    "/targets/zero"
  ];
  catalogNixosNames = builtins.attrNames catalogNixos;
  catalogDarwinNames = builtins.attrNames catalogDarwin;
  hasExpectedModules = machine: expectedModules: builtins.all (module: builtins.elem module machine.modules) expectedModules;
  zeroExpectedModules = [
    ../library/archetypes/desktop-nixos.nix
    ../modules/nixos/gaming.nix
    ../modules/services/caddy/nixos.nix
    ../machines/zero
  ];
  wweaverExpectedModules = [
    ../modules/services/bifrost/darwin.nix
    ../modules/services/omlx/darwin.nix
    ../modules/home-manager/aerospace.nix
    ../machines/wweaver
  ];
  headlessServerNixosSource = builtins.readFile ../library/archetypes/headless-server-nixos.nix;
  headlessMachineModuleSources = map (name: builtins.readFile (../machines + "/${name}/default.nix")) ["type-nas" "type-server-arm" "drlight"];
  nativeNixosNames = builtins.attrNames self.nixosConfigurations;
  nativeDarwinNames = builtins.attrNames self.darwinConfigurations;
  drlightConfig = self.nixosConfigurations.drlight.config;
  drlightToplevel = drlightConfig.system.build.toplevel;
  drlightMachinesProjection = (import ../library/machines/devenv.nix {inherit inputs;}).machines.drlight;
  drlightMachinesSystem = inputs.nixpkgs.lib.nixosSystem {
    system = catalog.drlight.system;
    specialArgs = {inherit inputs self;} // catalog.drlight.extraSpecialArgs;
    modules = [
      drlightMachinesProjection.nixos
      inputs.disko.nixosModules.disko
      inputs.nixos-facter-modules.nixosModules.facter
      {facter.reportPath = ../.machines/drlight/facter.json;}
      (import (inputs.devenv + "/src/modules/machines/recovery.nix"))
      (import (inputs.devenv + "/src/modules/machines/facts.nix"))
    ];
  };
  lydiaCatalog = catalog.Lydia;
  rootDevenv = import ../devenv.nix {inherit pkgs inputs;};
  machineModules = builtins.filter (module: builtins.isAttrs module && builtins.hasAttr "machines" module) rootDevenv.imports;
  machinesProjection = builtins.head machineModules;
  machinesNames = builtins.attrNames machinesProjection.machines;
  syntheticSpecialArgs = {
    inputs.synthetic = "constructor-input";
    mkUser = name: "user-${name}";
  };
  nestedArgumentModule = {
    inputs,
    mkUser,
    ...
  }: {
    config.nestedValue = "${inputs.synthetic}:${mkUser "nested"}";
  };
  rootArgumentModule = {
    inputs,
    mkUser,
    ...
  }: {
    imports = [nestedArgumentModule];
    config.rootValue = "${inputs.synthetic}:${mkUser "root"}";
  };
  argumentOptions = {lib, ...}: {
    options.rootValue = lib.mkOption {type = lib.types.str;};
    options.nestedValue = lib.mkOption {type = lib.types.str;};
  };
  withSpecialArgs = import ../library/machines/with-special-args.nix {inherit lib;};
  argumentEvaluation = lib.evalModules {
    modules = [
      (withSpecialArgs syntheticSpecialArgs rootArgumentModule)
      argumentOptions
    ];
  };
  representativeNixos = catalog.zero;
  representativeDarwin = catalog.wweaver;
  nativeZeroModules = projectMachineModules {
    machine = representativeNixos;
    includeDisko = true;
  };
  devenvZeroModules = projectMachineModules {machine = representativeNixos;};
  explicitDiskoModules = modules: builtins.filter (module: module == inputs.disko.nixosModules.disko) modules;
  projectedZero = machinesProjection.machines.zero.nixos;
  projectedBootstrap = machinesProjection.machines.bootstrap.nixos;
  projectedInstallerIso = machinesProjection.machines.installer-iso.nixos;
  projectedWweaver = machinesProjection.machines.wweaver."nix-darwin";
  projectedMegamanX = machinesProjection.machines.MegamanX."nix-darwin";
  devenvMegamanX = inputs.nix-darwin.lib.darwinSystem {
    system = machinesProjection.machines.MegamanX.system;
    specialArgs = {inherit inputs self;};
    modules = [projectedMegamanX];
  };
  projectedLydia = machinesProjection.machines.Lydia."nix-darwin";
  flakeLydiaFromMachines = inputs.nix-darwin.lib.darwinSystem {
    system = machinesProjection.machines.Lydia.system;
    specialArgs = {inherit inputs self;} // (lydiaCatalog.extraSpecialArgs or {});
    modules = [projectedLydia];
  };
  machinesZero = inputs.nixpkgs.lib.nixosSystem {
    inherit (representativeNixos) system;
    specialArgs = {inherit inputs self;};
    # devenv 2.4 imports the disko module before each Machines NixOS module.
    modules = [
      inputs.disko.nixosModules.disko
      projectedZero
      ({lib, ...}: {
        hardware.facter.reportPath = lib.mkForce null;
      })
    ];
  };
  machinesBootstrap = inputs.nixpkgs.lib.nixosSystem {
    inherit (catalog.bootstrap) system;
    specialArgs = {inherit inputs self;};
    modules = [projectedBootstrap];
  };
  machinesInstallerIso = inputs.nixpkgs.lib.nixosSystem {
    inherit (catalog.installer-iso) system;
    specialArgs = {inherit inputs self;};
    modules = [projectedInstallerIso];
  };
  nixosConstructorArgs = inputs // {inherit inputs;} // representativeNixos.extraSpecialArgs;
  darwinConstructorArgs = {inherit inputs;} // representativeDarwin.extraSpecialArgs;
  assertEqual = name: expected: actual:
    if expected == actual
    then ''echo "${name}: OK"''
    else throw "${name}: expected ${builtins.toJSON expected}, got ${builtins.toJSON actual}";
  drlightFacterReportTest = pkgs.runCommand "test-drlight-facter-report" {} ''
    echo "=== Testing Drlight Facter report privacy and hardware-detection data ==="
    ${assertEqual "Facter report excludes unique serial fields" false (hasKeyRecursive "serial" drlightFacterReport)}
    ${assertEqual "Facter report excludes unused SMBIOS identifiers" false (drlightFacterReport ? smbios)}
    ${assertEqual "Facter report retains the target platform" "x86_64-linux" drlightFacterReport.system}
    ${assertEqual "Facter report retains bare-metal detection" "none" drlightFacterReport.virtualisation}
    ${assertEqual "Facter report retains UEFI detection" true (drlightFacterReport.uefi.supported or false)}
    ${assertEqual "Facter report retains storage driver data" true (hasDriverModules (drlightFacterReport.hardware.disk or []))}
    ${assertEqual "Facter report retains interface names used for DHCP detection" true hasNamedNetworkInterface}
    touch $out
  '';
  test = pkgs.runCommand "test-machines-inventory" {} ''
    echo "=== Testing canonical machine inventory projections ==="
    ${assertEqual "root module receives constructor args" "constructor-input:user-root" argumentEvaluation.config.rootValue}
    ${assertEqual "nested import receives constructor args" "constructor-input:user-nested" argumentEvaluation.config.nestedValue}
    ${assertEqual "NixOS catalog/native names" catalogNixosNames nativeNixosNames}
    ${assertEqual "Darwin catalog/native names" catalogDarwinNames nativeDarwinNames}
    ${assertEqual "root devenv imports one Machines projection" 1 (builtins.length machineModules)}
    ${assertEqual "Catalog and Machines projections include the same generated and hand-maintained names" catalogNames machinesNames}
    ${assertEqual "all named machine modules live under machines/" true (builtins.all builtins.pathExists machineConfigPaths)}
    ${assertEqual "machine modules have been removed from hosts/ and targets/" true (builtins.all (path: !(builtins.pathExists path)) legacyMachineConfigPaths)}
    ${assertEqual "Devenv and flake use the same Nixpkgs revision" flakeNixpkgsRev devenvNixpkgsRev}
    ${assertEqual "type-server declares its Disko layout for native projection" true (catalog.type-server.disko or false)}
    ${assertEqual "type-server-arm declares its Disko layout for native projection" true (catalog.type-server-arm.disko or false)}
    ${assertEqual "headless server archetype leaves Disko injection to machine projections" false (lib.hasInfix "inputs.disko.nixosModules.disko" headlessServerNixosSource)}
    ${assertEqual "headless server archetype authorizes the shared monkey SSH key" true (lib.hasInfix "openssh.authorizedKeys.keys = [sshPublicKey]" headlessServerNixosSource)}
    ${assertEqual "headless machine modules do not duplicate monkey SSH key wiring" true (builtins.all (source: !(lib.hasInfix "users.users.monkey.openssh.authorizedKeys.keys" source)) headlessMachineModuleSources)}
    ${assertEqual "zero system" "x86_64-linux" representativeNixos.system}
    ${assertEqual "zero hostname" "zero" representativeNixos.hostname}
    ${assertEqual "zero retains its desktop, gaming, Caddy, and machine modules" true (hasExpectedModules representativeNixos zeroExpectedModules)}
    ${assertEqual "catalog records explicit disko metadata for zero" true (representativeNixos.disko or false)}
    ${assertEqual "native projection explicitly imports disko once" 1 (builtins.length (explicitDiskoModules nativeZeroModules))}
    ${assertEqual "Machines projection omits the catalog disko module" 0 (builtins.length (explicitDiskoModules devenvZeroModules))}
    ${assertEqual "zero auto-upgrade URL" "github:funkymonkeymonk/nix#zero" representativeNixos.overrides.autoUpgrade.flakeUrl}
    ${assertEqual "zero extra special args" ["mkUser"] (builtins.attrNames representativeNixos.extraSpecialArgs)}
    ${assertEqual "zero mkUser special arg is a function" true (builtins.isFunction representativeNixos.extraSpecialArgs.mkUser)}
    ${assertEqual "zero machine module retained" true (builtins.elem ../machines/zero representativeNixos.modules)}
    ${assertEqual "generated zero hostname" "zero" self.nixosConfigurations.zero.config.networking.hostName}
    ${assertEqual "generated zero system" "x86_64-linux" self.nixosConfigurations.zero.config.nixpkgs.hostPlatform.system}
    ${assertEqual "generated zero override" "github:funkymonkeymonk/nix#zero" self.nixosConfigurations.zero.config.myConfig.autoUpgrade.flakeUrl}
    ${assertEqual "native zero retains configured disko devices" true (builtins.attrNames self.nixosConfigurations.zero.config.disko.devices != [])}
    ${assertEqual "Machines zero system" "x86_64-linux" machinesProjection.machines.zero.system}
    ${assertEqual "Machines zero NixOS role" true (builtins.hasAttr "nixos" machinesProjection.machines.zero)}
    ${assertEqual "Drlight install securely provisions the OpNix token" {
      secret = "OPNIX_SERVICE_ACCOUNT_TOKEN";
      owner = "0:0";
      mode = "0600";
    } (machinesProjection.machines.drlight.install.secrets."/etc/opnix/token" or {})}
    ${assertEqual "Drlight retains configuration revision metadata" (self.rev or self.dirtyRev or null) drlightConfig.system.configurationRevision}
    ${assertEqual "Drlight Machines projection retains configuration revision metadata" (self.rev or self.dirtyRev or null) drlightMachinesSystem.config.system.configurationRevision}
    ${assertEqual "Machines Darwin includes the source configuration revision" (self.rev or self.dirtyRev or null) flakeLydiaFromMachines.config.system.configurationRevision}
    ${assertEqual "Drlight omits the flake-only skills repository" null (drlightConfig.myConfig.skills.repository or null)}
    ${assertEqual "Drlight imports the Devenv recovery service" true (drlightConfig.systemd.services.devenv-machines-recover.enable or false)}
    ${assertEqual "Drlight records Devenv machine facts" true (drlightConfig ? devenvMachineFacts)}
    ${assertEqual "Drlight facter loads its tracked report" drlightFacterReport drlightConfig.facter.report}
    ${assertEqual "Drlight flake toplevel matches the Devenv Machines system" drlightToplevel.outPath drlightMachinesSystem.config.system.build.toplevel.outPath}
    ${assertEqual "Machines zero evaluates its NixOS module stack" "zero" machinesZero.config.networking.hostName}
    ${assertEqual "Machines zero projection evaluates a complete system derivation" true (builtins.isString machinesZero.config.system.build.toplevel.drvPath)}
    ${assertEqual "Machines zero has disko devices from the automatic module" true (builtins.attrNames machinesZero.config.disko.devices != [])}
    ${assertEqual "Machines bootstrap evaluates its NixOS module stack" "nixos-bootstrap" machinesBootstrap.config.networking.hostName}
    ${assertEqual "Machines installer ISO evaluates its NixOS module stack" "nixos-installer" machinesInstallerIso.config.networking.hostName}
    ${assertEqual "zero projection retains NixOS constructor arguments" (builtins.attrNames nixosConstructorArgs) (builtins.attrNames (projectedZero.config._module.args or {}))}
    ${assertEqual "zero projection supplies root nixpkgs input" inputs.nixpkgs.outPath projectedZero.config._module.args.nixpkgs.outPath}
    ${assertEqual "zero projection supplies inputs set" inputs.nixpkgs.outPath projectedZero.config._module.args.inputs.nixpkgs.outPath}
    ${assertEqual "zero projection supplies mkUser" true (builtins.isFunction projectedZero.config._module.args.mkUser)}
    ${assertEqual "zero projection wraps module paths" true (builtins.any builtins.isFunction projectedZero.imports)}
    ${assertEqual "bootstrap projection retains raw constructor arguments" [] (builtins.attrNames (projectedBootstrap.config._module.args or {}))}
    ${assertEqual "bootstrap projection wraps module paths" true (builtins.isFunction (builtins.head projectedBootstrap.imports))}
    ${assertEqual "installer ISO projection retains inputs argument" ["inputs"] (builtins.attrNames (projectedInstallerIso.config._module.args or {}))}
    ${assertEqual "installer ISO projection supplies inputs set" inputs.nixpkgs.outPath projectedInstallerIso.config._module.args.inputs.nixpkgs.outPath}
    ${assertEqual "installer ISO projection wraps module paths" true (builtins.isFunction (builtins.head projectedInstallerIso.imports))}
    ${assertEqual "wweaver system" "aarch64-darwin" representativeDarwin.system}
    ${assertEqual "wweaver generated host platform follows the catalog" representativeDarwin.system self.darwinConfigurations.wweaver.config.nixpkgs.hostPlatform.system}
    ${assertEqual "Darwin Machines projection host platform follows the catalog" representativeDarwin.system devenvMegamanX.config.nixpkgs.hostPlatform.system}
    ${assertEqual "wweaver hostname" "wweaver" representativeDarwin.hostname}
    ${assertEqual "wweaver retains its Bifrost, OMLX, Aerospace, and machine modules" true (hasExpectedModules representativeDarwin wweaverExpectedModules)}
    ${assertEqual "wweaver extra special args" ["mkUser"] (builtins.attrNames representativeDarwin.extraSpecialArgs)}
    ${assertEqual "Machines wweaver system" "aarch64-darwin" machinesProjection.machines.wweaver.system}
    ${assertEqual "Machines wweaver nix-darwin role" true (builtins.hasAttr "nix-darwin" machinesProjection.machines.wweaver)}
    ${assertEqual "MegamanX Machines evaluates a nix-darwin build derivation" true (builtins.isString devenvMegamanX.config.system.build.toplevel.drvPath)}
    ${assertEqual "Lydia is marked Devenv-managed in the canonical catalog" true (lydiaCatalog.devenvManaged or false)}
    ${assertEqual "Lydia native flake output preserves Devenv projection hostname" flakeLydiaFromMachines.config.networking.hostName self.darwinConfigurations.Lydia.config.networking.hostName}
    ${assertEqual "Lydia native flake output preserves Devenv projection host platform" flakeLydiaFromMachines.config.nixpkgs.hostPlatform.system self.darwinConfigurations.Lydia.config.nixpkgs.hostPlatform.system}
    ${assertEqual "Lydia Devenv projection carries source revision metadata" (self.rev or self.dirtyRev or null) flakeLydiaFromMachines.config.system.configurationRevision}
    ${assertEqual "Lydia Machines projection carries skills repository metadata" (inputs.personal-skills.outPath or null) flakeLydiaFromMachines.config.myConfig.skills.repository}
    ${assertEqual "Lydia native flake output matches the Devenv projection toplevel" flakeLydiaFromMachines.config.system.build.toplevel.outPath self.darwinConfigurations.Lydia.config.system.build.toplevel.outPath}
    ${assertEqual "Lydia Devenv projection preserves Determinate Nix ownership" false flakeLydiaFromMachines.config.nix.enable}
    ${assertEqual "wweaver projection retains Darwin constructor arguments" (builtins.attrNames darwinConstructorArgs) (builtins.attrNames (projectedWweaver.config._module.args or {}))}
    ${assertEqual "wweaver projection supplies inputs set" inputs.nixpkgs.outPath projectedWweaver.config._module.args.inputs.nixpkgs.outPath}
    ${assertEqual "wweaver projection supplies mkUser" true (builtins.isFunction projectedWweaver.config._module.args.mkUser)}
    ${assertEqual "wweaver projection wraps module paths" true (builtins.any builtins.isFunction projectedWweaver.imports)}
    echo "All machine inventory projection tests passed"
    touch $out
  '';
in {
  inherit drlightFacterReportTest;
  machinesInventory = test;
}
