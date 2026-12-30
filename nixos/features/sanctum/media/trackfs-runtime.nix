{
  lib,
  utils,
  pkgs,
  trackfs,
  library,
  downloads,
  mount,
  ready,
  catalogs,
  folder,
  strictLidarr,
  setup,
  requiredPaths,
}: {
  programs.fuse = {
    enable = true;
    userAllowOther = true;
  };
  users.users.trackfs = {
    isSystemUser = true;
    group = "media";
  };
  systemd.services.trackfs = {
    description = "Read-only FLAC tracks for Jellyfin";
    after = [setup];
    requires = [setup];
    wantedBy = ["multi-user.target"];
    unitConfig = {
      ConditionPathExists = requiredPaths;
      RequiresMountsFor = [library downloads];
    };
    serviceConfig = {
      User = "trackfs";
      Group = "media";
      RuntimeDirectory = "trackfs";
      RuntimeDirectoryMode = "0750";
      CacheDirectory = "trackfs";
      CacheDirectoryMode = "0700";
      UMask = "0077";
      ExecStart = "${lib.getExe trackfs} ${library} ${downloads} ${mount} --allow-other --catalogs ${catalogs} ${utils.escapeSystemdExecArg "--folder=${folder}"} --manifest ${builtins.dirOf mount}/albums.json";
      ExecStop = "/run/wrappers/bin/fusermount3 -uz ${mount}";
      TimeoutStartSec = 120;
      Restart = "on-failure";
      RestartSec = 5;
    };
    environment = {
      PATH = lib.mkForce "/run/wrappers/bin:${lib.makeBinPath [pkgs.coreutils pkgs.util-linux]}";
      TMPDIR = "/var/cache/trackfs";
    };
    preStart = ''
      test -d ${library} && test -d ${downloads} || exit 1
      rm -f ${builtins.dirOf mount}/albums.json
      mkdir -p ${mount}
    '';
    postStart = ''
      until mountpoint -q ${mount}; do
        kill -0 "$MAINPID" 2>/dev/null || exit 1;
        sleep 0.1
      done
      ln -s ${mount} ${ready}
    '';
    postStop = ''
      unlink ${ready} || true
      if mountpoint -q ${mount}; then fusermount3 -uz ${mount}; fi
    '';
  };
  systemd.services.lidarr = {
    after = ["trackfs.service"];
    partOf = lib.optional strictLidarr "trackfs.service";
    wants = lib.optional (!strictLidarr) "trackfs.service";
    bindsTo = lib.optional strictLidarr "trackfs.service";
  };
  systemd.services.jellyfin = {
    after = ["trackfs.service"];
    wants = ["trackfs.service"];
    serviceConfig.BindReadOnlyPaths = ["-${ready}:${library}"];
  };
}
