# Configure the shared cache in Determinate Nix's managed Darwin configuration.
{
  config,
  lib,
  ...
}: {
  config = lib.mkIf config.myConfig.cachix.enable {
    determinateNix.customSettings = {
      substituters = config.nix.settings.substituters;
      trusted-public-keys = config.nix.settings.trusted-public-keys;
    };
  };
}
