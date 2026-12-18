{
  config,
  pkgs,
  ...
}: let
  inherit (config.sanctum.media) stateDir;
  unit = "restic-backups-tai-media";
  target = "/srv/backups/tai-media";
  dumps = "/var/cache/${unit}/databases";
in {
  services.restic.backups.tai-media = {
    initialize = true;
    repository = target;
    passwordFile = "/run/credentials/${unit}.service/restic";
    timerConfig = {
      OnCalendar = "*-*-* 03:15:00";
      Persistent = true;
      RandomizedDelaySec = "10m";
    };
    paths =
      [
        dumps
        "${stateDir}/trackfs"
        "${stateDir}/qbittorrent/qBittorrent/data/BT_backup"
        "${stateDir}/jellyfin/config"
        "${stateDir}/jellyfin/data/plugins/configurations"
        "${stateDir}/seerr/settings.json"
        "${stateDir}/bazarr/config/config.yaml"
        "/var/lib/updaterr"
      ]
      ++ map (name: "${stateDir}/${name}/config.xml") ["lidarr" "prowlarr" "radarr" "sonarr"];
    pruneOpts = ["--keep-daily 7" "--keep-weekly 4" "--keep-monthly 6"];
    checkOpts = ["--read-data-subset=2%"];
    backupPrepareCommand = ''
      set -eu
      umask 077
      ${pkgs.coreutils}/bin/mkdir -p ${target}
      ${pkgs.python3}/bin/python3 -I -B ${./media/snapshot.py} ${stateDir} ${dumps}
      ${pkgs.util-linux}/bin/runuser -u jellystat -- ${config.services.postgresql.package}/bin/pg_dump -Fc jellystat > ${dumps}/jellystat.dump
    '';
    backupCleanupCommand = ''
      ${pkgs.coreutils}/bin/rm -f -- ${dumps}/{lidarr,radarr,sonarr,prowlarr,jellyfin,bazarr,seerr,navidrome,kuma,scrutiny,beets}.db{,-wal,-shm,-journal} ${dumps}/jellystat.dump
      ${pkgs.coreutils}/bin/rmdir --ignore-fail-on-non-empty ${dumps}
    '';
  };
  systemd.services.${unit} = {
    requires = ["tai-media-keys.service" "postgresql.service"];
    after = ["tai-media-keys.service" "postgresql.service"];
    unitConfig = {
      ConditionPathExists = ["${stateDir}/.enabled"];
      RequiresMountsFor = ["/srv/backups"];
      AssertPathIsMountPoint = "/srv/backups";
    };
    serviceConfig = {
      LoadCredentialEncrypted = ["restic:/var/lib/tai-media-keys/restic"];
      UMask = "0077";
      Nice = 15;
      IOSchedulingClass = "idle";
      TimeoutStartSec = "3h";
    };
  };
}
