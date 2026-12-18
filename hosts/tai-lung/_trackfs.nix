{trackfs}: {
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (config.sanctum.media) stateDir;
  library = lib.head config.nixflix.lidarr.mediaDirs;
  downloads = config.nixflix.torrentClients.qbittorrent.categories.music;
  mount = "/run/trackfs/view";
  setup = "nixflix-setup-dirs.service";
  mappedAlbums = [
    "Metallica/72 Seasons"
    "Metallica/Death Magnetic"
    "Metallica/Reload"
    "Сектор Газа/Гуляй, мужик!"
    "Сектор Газа/Зловещие мертвецы"
    "Сектор Газа/Ядрена вошь"
  ];
in {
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
      ConditionPathExists = "${stateDir}/.enabled";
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
      ExecStart = "${lib.getExe trackfs} ${library} ${downloads} ${mount} --allow-other --catalogs ${stateDir}/trackfs";
      Restart = "on-failure";
      RestartSec = 5;
    };
    environment = {
      PATH = lib.mkForce "/run/wrappers/bin:${lib.makeBinPath [pkgs.coreutils pkgs.util-linux]}";
      TMPDIR = "/var/cache/trackfs";
    };
    preStart = ''
      test -d ${library} && test -d ${downloads} || exit 1
      mkdir -p ${mount}
    '';
    postStart = ''
      for attempt in {1..100}; do
        if mountpoint -q ${mount}; then
          ln -s view /run/trackfs/ready
          exit 0
        fi
        sleep 0.1
      done
      exit 1
    '';
    postStop = ''
      unlink /run/trackfs/ready || true
      fusermount3 -uz ${mount} || true
    '';
  };
  systemd.services.lidarr = {
    after = ["trackfs.service"];
    wants = ["trackfs.service"];
    serviceConfig.BindReadOnlyPaths = map (album: builtins.toJSON "-/run/trackfs/ready/${album}:${library}/${album}") (mappedAlbums ++ ["CUE Albums"]);
  };
  systemd.services.jellyfin = {
    after = ["trackfs.service"];
    wants = ["trackfs.service"];
    serviceConfig.BindReadOnlyPaths = ["-/run/trackfs/ready:${library}"];
  };
}
