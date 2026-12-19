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
  layout = import ./_layout.nix {inherit config lib;};
  inherit (layout) state serviceState;
  jellystat = sanctum.jellystat.enable or false;
  dependencies = lib.optional jellystat "postgresql.target";
  dumpJellystat = let
    env = config.systemd.services.jellystat.environment;
  in
    lib.escapeShellArgs [
      "${pkgs.util-linux}/bin/runuser"
      "-u"
      env.POSTGRES_USER
      "--"
      "${config.services.postgresql.finalPackage}/bin/pg_dump"
      "-h"
      env.POSTGRES_IP
      "-p"
      env.POSTGRES_PORT
      "-Fc"
      env.POSTGRES_DB
    ];
  required = layout.databases // dbs;
  kuma = config.services.uptime-kuma;
  dbs =
    lib.optionalAttrs config.services.navidrome.enable {
      navidrome = layout.navidromeDatabase;
    }
    // lib.optionalAttrs (kuma.enable && kuma.settings.UPTIME_KUMA_DB_TYPE == "sqlite") {
      kuma = "/var/lib/private/uptime-kuma/kuma.db";
    }
    // lib.optionalAttrs config.services.scrutiny.enable {
      scrutiny = "/var/lib/private/scrutiny/scrutiny.db";
    };
  optional = lib.optionalAttrs media.beets.enable {
    beets = layout.beetsDatabase;
  };
  manifest = pkgs.writeText "media-sqlite.json" (builtins.toJSON {inherit required optional;});
  snapshot = "${pkgs.python3}/bin/python3 -I -B ${./snapshot.py} ${manifest} ${dumps}";
  generated =
    [
      "${state.jellyfin}/data/plugins/configurations"
      "${state.jellyfin}/data/root/default"
    ]
    ++ lib.optional media.trackfs.enable layout.trackfs.catalogs
    ++ lib.optional (sanctum.updaterr.enable or false) serviceState.updaterr
    ++ lib.optional media.yandexMusic.enable serviceState.tai-yandex-music
    ++ lib.optional (layout.downloaders != []) "${serviceState.tai-music-fetch}/ledger.json"
    ++ lib.optional (lib.elem "tai-albums" layout.downloaders) "${serviceState.tai-albums}/qBittorrent/data/BT_backup";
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
    warnings = lib.optional (kuma.enable && !(dbs ? kuma)) "The media backup excludes Uptime Kuma on an external database.";
    assertions = [
      {
        assertion = lib.all (name: let service = config.systemd.services.${name} or null; in service == null || "/var/lib/${service.serviceConfig.StateDirectory or ""}" == serviceState.${name}) (builtins.attrNames serviceState);
        message = "sanctum.media.backup: auxiliary services must use their configured state directories.";
      }
      {
        assertion = !(dbs ? kuma) || (kuma.settings.DATA_DIR == "/var/lib/uptime-kuma/" && config.systemd.services.uptime-kuma.serviceConfig.DynamicUser);
        message = "sanctum.media.backup: Uptime Kuma must use its default private SQLite directory.";
      }
      {
        assertion = !(dbs ? scrutiny) || (config.systemd.services.scrutiny.environment.SCRUTINY_WEB_DATABASE_LOCATION == "/var/lib/scrutiny/scrutiny.db" && config.systemd.services.scrutiny.serviceConfig.DynamicUser);
        message = "sanctum.media.backup: Scrutiny must use its default private SQLite database.";
      }
      {
        assertion = lib.all (dir: !lib.hasPrefix "${dir}/" "${target}/" && !lib.hasPrefix "${target}/" "${dir}/") [stateDir media.mediaDir];
        message = "sanctum.media.backup: keep the repository separate from application state and media.";
      }
    ];
    systemd.tmpfiles.rules = ["d ${cfg.mountPoint} 0750 root root -"];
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
          "${layout.qbData}/BT_backup"
          "${state.jellyfin}/config"
          layout.seerrSettings
          layout.bazarrSettings
        ]
        ++ lib.optional (!media.configureApplications) layout.webui
        ++ map layout.xml layout.arr;
      dynamicFilesFrom = ''
        set -eu
        for path in ${lib.escapeShellArgs generated}; do
          if test -e "$path"; then printf '%s\n' "$path"; fi
        done
      '';
      pruneOpts = ["--keep-daily 7" "--keep-weekly 4" "--keep-monthly 6"];
      checkOpts = ["--read-data-subset=2%"];
      backupPrepareCommand = ''
        set -eu
        umask 077
        ${pkgs.coreutils}/bin/mkdir -p ${target}
        ${snapshot}
        ${lib.optionalString jellystat "${dumpJellystat} > ${dumps}/jellystat.dump"}
      '';
      backupCleanupCommand = "${snapshot} --cleanup";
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
