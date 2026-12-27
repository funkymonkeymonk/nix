{
  pkgs,
  self,
  ...
}: let
  inherit (pkgs) lib;
  cacheUrl = "https://funkymonkeymonk.cachix.org";
  cacheKey = "funkymonkeymonk.cachix.org-1:SO7Wri4Z3GFCMY8IaX6u3okXKVX8qjMtxag2hwgG6uI=";
  flakeText = builtins.readFile ../flake.nix;
  nixosConfigurations = self.nixosConfigurations or {};
  darwinConfigurations = self.darwinConfigurations or {};
  deployedNixos = builtins.removeAttrs nixosConfigurations ["bootstrap" "installer-iso"];
  hasCache = config:
    builtins.elem cacheUrl (config.nix.settings.substituters or [])
    && builtins.elem cacheKey (config.nix.settings.trusted-public-keys or []);
  hasDeterminateCache = config:
    builtins.elem cacheUrl (config.determinateNix.customSettings.substituters or [])
    && builtins.elem cacheKey (config.determinateNix.customSettings.trusted-public-keys or []);
  hasFlakeCache = builtins.all (setting: lib.hasInfix setting flakeText) [
    ''extra-substituters = ["${cacheUrl}"]''
    ''extra-trusted-public-keys = ["${cacheKey}"]''
  ];
  allNixosTrustCache = builtins.all (name: hasCache deployedNixos.${name}.config) (builtins.attrNames deployedNixos);
  allDarwinTrustCache = builtins.all (name: hasCache darwinConfigurations.${name}.config) (builtins.attrNames darwinConfigurations);
  allDarwinDeterminateTrustCache = builtins.all (name: hasDeterminateCache darwinConfigurations.${name}.config) (builtins.attrNames darwinConfigurations);
in {
  binaryCacheConfiguration = pkgs.runCommand "binary-cache-configuration" {} ''
    ${
      if hasFlakeCache
      then ""
      else "echo 'FAIL: flake must advertise the shared cache' >&2; exit 1"
    }
    ${
      if builtins.length (builtins.attrNames deployedNixos) > 0 && allNixosTrustCache
      then ""
      else "echo 'FAIL: every deployed NixOS target must trust the shared cache' >&2; exit 1"
    }
    ${
      if builtins.length (builtins.attrNames darwinConfigurations) > 0 && allDarwinTrustCache
      then ""
      else "echo 'FAIL: every Darwin target must trust the shared cache' >&2; exit 1"
    }
    ${
      if builtins.length (builtins.attrNames darwinConfigurations) > 0 && allDarwinDeterminateTrustCache
      then ""
      else "echo 'FAIL: every Darwin target must configure Determinate Nix to trust the shared cache' >&2; exit 1"
    }
    touch $out
  '';
}
