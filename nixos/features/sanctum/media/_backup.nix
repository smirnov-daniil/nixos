{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (config) sanctum;
  media = sanctum.media;
  cfg = media.backup;
  inherit (media) stateDir;
  unit = "restic-backups-tai-media";
  target = "${cfg.mountPoint}/tai-media";
  dumps = "/var/cache/${unit}/databases";
  apps = ["lidarr" "prowlarr" "radarr" "sonarr"];
  jellystat = sanctum.jellystat.enable or false;
  dependencies = lib.optional jellystat "postgresql.service";
  required =
    lib.genAttrs apps (name: "${stateDir}/${name}/${name}.db")
    // {
      jellyfin = "${stateDir}/jellyfin/data/data/jellyfin.db";
      bazarr = "${stateDir}/bazarr/db/bazarr.db";
      seerr = "${stateDir}/seerr/db/db.sqlite3";
    };
  optional =
    lib.optionalAttrs config.services.navidrome.enable {
      navidrome = "${config.services.navidrome.settings.DataFolder or "/var/lib/navidrome"}/navidrome.db";
    }
    // lib.optionalAttrs config.services.uptime-kuma.enable {
      kuma = "/var/lib/private/uptime-kuma/kuma.db";
    }
    // lib.optionalAttrs config.services.scrutiny.enable {
      scrutiny = "/var/lib/private/scrutiny/scrutiny.db";
    }
    // lib.optionalAttrs media.beets.enable {
      beets = "/var/lib/tai-beets/library.db";
    };
  manifest = pkgs.writeText "media-sqlite.json" (builtins.toJSON {inherit required optional;});
  databases = lib.concatStringsSep "," (builtins.attrNames (required // optional));
in {
  imports = [../_credentials.nix];
  options.sanctum.media.backup = {
    enable = lib.mkEnableOption "local Restic backups of media application state";
    mountPoint = lib.mkOption {
      type = lib.types.strMatching "/[A-Za-z0-9_-]+(/[A-Za-z0-9_-]+)*";
      description = "Mounted filesystem for the local Restic repository.";
    };
    schedule = lib.mkOption {
      type = lib.types.str;
      default = "*-*-* 03:15:00";
    };
  };

  config = lib.mkIf (media.enable && cfg.enable) {
    assertions = [
      {
        assertion = lib.all (dir: !lib.hasPrefix "${dir}/" "${target}/" && !lib.hasPrefix "${target}/" "${dir}/") [stateDir media.mediaDir];
        message = "sanctum.media.backup: keep the repository separate from application state and media.";
      }
    ];
    sanctum.generatedCredentials.restic = [unit];
    services.restic.backups.tai-media = {
      initialize = true;
      repository = target;
      passwordFile = "/run/credentials/${unit}.service/restic";
      timerConfig = {
        OnCalendar = cfg.schedule;
        Persistent = true;
        RandomizedDelaySec = "10m";
      };
      paths =
        [
          dumps
          "${stateDir}/qbittorrent/qBittorrent/data/BT_backup"
          "${stateDir}/jellyfin/config"
          "${stateDir}/jellyfin/data/plugins/configurations"
          "${stateDir}/seerr/settings.json"
          "${stateDir}/bazarr/config/config.yaml"
        ]
        ++ lib.optional media.trackfs.enable "${stateDir}/trackfs"
        ++ lib.optional (sanctum.updaterr.enable or false) "/var/lib/updaterr"
        ++ map (name: "${stateDir}/${name}/config.xml") apps;
      pruneOpts = ["--keep-daily 7" "--keep-weekly 4" "--keep-monthly 6"];
      checkOpts = ["--read-data-subset=2%"];
      backupPrepareCommand = ''
        set -eu
        umask 077
        ${pkgs.coreutils}/bin/mkdir -p ${target}
        ${pkgs.python3}/bin/python3 -I -B ${./snapshot.py} ${manifest} ${dumps}
        ${lib.optionalString jellystat "${pkgs.util-linux}/bin/runuser -u jellystat -- ${config.services.postgresql.package}/bin/pg_dump -Fc jellystat > ${dumps}/jellystat.dump"}
      '';
      backupCleanupCommand = ''
        ${pkgs.coreutils}/bin/rm -f -- ${dumps}/{${databases}}.db{,-wal,-shm,-journal} ${dumps}/jellystat.dump
        ${pkgs.coreutils}/bin/rmdir --ignore-fail-on-non-empty ${dumps}
      '';
    };
    systemd.services.${unit} = {
      requires = dependencies;
      after = dependencies;
      unitConfig = {
        ConditionPathExists = media.requiredPaths;
        RequiresMountsFor = [cfg.mountPoint];
        AssertPathIsMountPoint = cfg.mountPoint;
      };
      serviceConfig = {
        UMask = "0077";
        Nice = 15;
        IOSchedulingClass = "idle";
        TimeoutStartSec = "3h";
      };
    };
  };
}
