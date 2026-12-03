{pkgs, ...}: {
  boot.supportedFilesystems = ["zfs"];
  boot.zfs.extraPools = ["media"];

  # Set the pool and library mountpoints as part of import, before the ZFS
  # import target allows the later ZFS mount unit to run.
  systemd.services.zfs-import-media = {
    before = ["zfs-import.target"];
    postStart = ''
      ${pkgs.zfs}/sbin/zfs set mountpoint=none media
      ${pkgs.zfs}/sbin/zfs set mountpoint=/srv/media media/library
    '';
  };

  systemd.services.jellyfin = {
    after = ["zfs-mount.service"];
    unitConfig.ConditionPathIsMountPoint = "/srv/media";
  };

  systemd.tmpfiles.rules = [
    "d /srv/local/state 0750 root root - -"
  ];
}
