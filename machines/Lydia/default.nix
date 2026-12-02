{
  inputs,
  lib,
  ...
}: {
  # Target system: aarch64-darwin
  imports = [
    ../../library/archetypes/workstation-darwin.nix
  ];

  system.stateVersion = 4;
  system.primaryUser = "monkey";
  myConfig.users = lib.mkDefault [
    {
      name = "monkey";
      fullName = "monkey";
      email = "me@willweaver.dev";
    }
  ];

  # Keep normal SSH access available for remote deployment and recovery.
  myConfig.ssh.enable = true;

  myConfig.roles."developer".enable = true;
  myConfig.roles."desktop".enable = true;
  myConfig.roles."workstation".enable = true;
  myConfig.roles."agent-skills".enable = true;
  myConfig.roles."pi".enable = true;

  launchd.daemons.nix-auto-upgrade = {
    serviceConfig = {
      ProgramArguments = [
        "${inputs.nix-darwin.packages.aarch64-darwin.darwin-rebuild}/bin/darwin-rebuild"
        "switch"
        "--flake"
        "github:funkymonkeymonk/nix#Lydia"
      ];
      StartCalendarInterval = {
        Hour = 2;
        Minute = 0;
      };
      StandardOutPath = "/var/log/nix-auto-upgrade.log";
      StandardErrorPath = "/var/log/nix-auto-upgrade.log";
    };
  };
}
