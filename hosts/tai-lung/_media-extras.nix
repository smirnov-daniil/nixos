{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (config.sanctum.media) stateDir mediaDir;
  gate = "${stateDir}/.enabled";
  local = "127.0.0.1";
  musicDomain = "navidrome.${config.sanctum.domain}";
  keys = "/var/lib/tai-media-keys";
  guarded = {unitConfig.ConditionPathExists = [gate];};
  withKey = name: {
    requires = ["tai-media-keys.service"];
    after = ["tai-media-keys.service"];
    serviceConfig.LoadCredentialEncrypted = ["${name}:${keys}/${name}"];
  };
  beetConfig = pkgs.writeText "beets.yaml" (builtins.toJSON {
    directory = "${mediaDir}/music";
    library = "/var/lib/tai-beets/library.db";
    plugins = ["fetchart" "embedart"];
    import = {
      copy = true;
      move = false;
      write = true;
      quiet = true;
      quiet_fallback = "skip";
      duplicate_action = "skip";
      incremental = true;
      incremental_skip_later = true;
    };
    paths.default = "$albumartist/$album/$track $title";
    match.strong_rec_thresh = 0.04;
  });
in {
  sanctum.services.navidrome = {
    enable = true;
    domain = musicDomain;
    port = config.services.navidrome.settings.Port;
  };
  services.nginx.virtualHosts.${musicDomain}.locations."/".extraConfig = ''
    access_log off;
    if (!-f /run/navidrome-public/ready) { return 503; }
    proxy_buffering off;
  '';
  services.navidrome = {
    enable = true;
    group = "media";
    settings = {
      Address = local;
      Port = 4533;
      Scanner.Schedule = "@every 30m";
      EnableSharing = false;
      EnableDownloads = false;
    };
  };
  sanctum.services.feishin = {
    enable = true;
    domain = "music.${config.sanctum.domain}";
    port = 4534;
  };
  services.feishin = {
    enable = true;
    domain = "music.localhost";
    settings = {
      ANALYTICS_DISABLED = "true";
      SERVER_NAME = "Tai Lung";
      SERVER_URL = "https://${musicDomain}";
      SERVER_TYPE = "navidrome";
    };
    nginx = {
      enable = true;
      virtualHost.listen = [
        {
          addr = local;
          port = config.sanctum.services.feishin.port;
        }
      ];
    };
  };
  systemd.tmpfiles.rules = ["d ${mediaDir}/music-inbox 2770 lidarr media -"];
  services.postgresql = {
    ensureDatabases = ["jellystat"];
    ensureUsers = [
      {
        name = "jellystat";
        ensureDBOwnership = true;
      }
    ];
  };
  users.groups.jellystat = {};
  users.users.jellystat = {
    isSystemUser = true;
    group = "jellystat";
  };
  services.uptime-kuma = {
    enable = true;
    settings.UPTIME_KUMA_DB_TYPE = "sqlite";
  };
  environment.systemPackages = [
    (pkgs.writeShellScriptBin "tai-kuma-monitors" ''
      exec ${pkgs.python3}/bin/python3 -I -B ${./media/kuma.py} ${lib.getExe pkgs.nodejs} ${./media/kuma.js} ${config.services.uptime-kuma.package}/lib/node_modules/uptime-kuma/node_modules/socket.io-client "$@"
    '')
  ];
  services.scrutiny = {
    enable = true;
    settings.web.listen = {
      host = local;
      port = 8085;
    };
    collector.schedule = "*-*-* 06,18:10:00";
  };
  services.influxdb2.settings.http-bind-address = "127.0.0.1:8086";
  services.btrfs.autoScrub = {
    enable = true;
    fileSystems = ["/srv/media"];
    interval = "Sun *-*-01..07 04:00:00";
  };
  systemd.services = lib.mkMerge [
    (lib.genAttrs ["navidrome" "uptime-kuma" "scrutiny" "scrutiny-collector" "tai-beets" "jellystat" "tai-media-keys"] (_: guarded))
    {
      tai-media-keys = {
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          StateDirectory = "tai-media-keys";
          StateDirectoryMode = "0700";
          UMask = "0077";
        };
        script = ''
          set -euo pipefail
          for name in restic jwt scrutiny; do
            file="${keys}/$name"
            if [[ ! -e "$file" ]]; then
              ${pkgs.openssl}/bin/openssl rand -hex 48 | ${pkgs.systemd}/bin/systemd-creds encrypt --with-key=host --name="$name" - "$file.new"
              mv -T "$file.new" "$file"
            fi
          done
        '';
      };
      scrutiny = lib.mkMerge [
        (withKey "scrutiny")
        {
          serviceConfig.ExecStart = lib.mkForce (pkgs.writeShellScript "scrutiny-start" ''
            set -eu
            SCRUTINY_WEB_INFLUXDB_TOKEN=$(<"$CREDENTIALS_DIRECTORY/scrutiny")
            SCRUTINY_WEB_INFLUXDB_INIT_PASSWORD=$(printf '%s' "$SCRUTINY_WEB_INFLUXDB_TOKEN" | ${pkgs.coreutils}/bin/sha256sum | ${pkgs.coreutils}/bin/cut -c1-48)
            export SCRUTINY_WEB_INFLUXDB_TOKEN SCRUTINY_WEB_INFLUXDB_INIT_PASSWORD
            exec ${lib.getExe config.services.scrutiny.package} start --config /run/scrutiny/config.yaml
          '');
        }
      ];
      navidrome = {
        after = ["trackfs.service"];
        requires = ["trackfs.service"];
        environment.ND_MUSICFOLDER = "${mediaDir}/music";
        serviceConfig.BindReadOnlyPaths = ["/run/trackfs/view:${mediaDir}/music"];
      };
      navidrome-public = {
        wantedBy = ["navidrome.service"];
        after = ["navidrome.service"];
        bindsTo = ["navidrome.service"];
        partOf = ["navidrome.service"];
        serviceConfig = {
          User = "navidrome";
          Group = "media";
          RuntimeDirectory = "navidrome-public";
          ProtectSystem = "strict";
          PrivateNetwork = true;
          Type = "simple";
          RemainAfterExit = true;
        };
        script = ''
          until [ "$(${pkgs.sqlite}/bin/sqlite3 -readonly /var/lib/navidrome/navidrome.db 'SELECT EXISTS(SELECT 1 FROM user WHERE is_admin = 1)')" = 1 ]; do
            sleep 10
          done
          touch /run/navidrome-public/ready
        '';
      };
      tai-beets = {
        startAt = "*-*-* *:23:00";
        environment.HOME = "/var/lib/tai-beets";
        unitConfig.ConditionDirectoryNotEmpty = "${mediaDir}/music-inbox";
        serviceConfig = {
          Type = "oneshot";
          User = "lidarr";
          Group = "media";
          StateDirectory = "tai-beets";
          ExecStart = "${pkgs.beets}/bin/beet -c ${beetConfig} import -q ${mediaDir}/music-inbox";
          ProtectSystem = "strict";
          ReadWritePaths = ["${mediaDir}/music"];
          PrivateTmp = true;
          NoNewPrivileges = true;
          UMask = "0007";
          Nice = 15;
        };
      };
      postgresql-setup.preStart = ''
        if [ "$(psql -X -d postgres -v ON_ERROR_STOP=1 -Atc "SELECT NOT EXISTS (SELECT FROM pg_database WHERE datname = 'jellystat')")" = t ]; then
          psql -X -d postgres -v ON_ERROR_STOP=1 -c 'CREATE DATABASE jellystat TEMPLATE template0'
        fi
      '';
      jellystat = lib.mkMerge [
        (withKey "jwt")
        {
          wantedBy = ["multi-user.target"];
          after = ["postgresql-setup.service"];
          requires = ["postgresql-setup.service"];
          environment = {
            POSTGRES_USER = "jellystat";
            POSTGRES_DB = "jellystat";
            POSTGRES_IP = "/run/postgresql";
            POSTGRES_PORT = toString config.services.postgresql.settings.port;
            POSTGRES_PASSWORD = "";
            JS_PORT = "3003";
            JS_LISTEN_IP = local;
            JS_BACKUP_DIR = "/var/lib/jellystat/backups";
            JS_ENV_DIR = "/var/lib/jellystat/env";
          };
          script = ''
            set -eu
            JWT_SECRET=$(<"$CREDENTIALS_DIRECTORY/jwt")
            export JWT_SECRET
            exec ${lib.getExe pkgs.jellystat}
          '';
          serviceConfig = {
            User = "jellystat";
            Group = "jellystat";
            StateDirectory = "jellystat";
            StateDirectoryMode = "0700";
            Restart = "on-failure";
            RestartSec = 20;
            PrivateTmp = true;
            ProtectSystem = "strict";
            NoNewPrivileges = true;
          };
        }
      ];
    }
  ];
}
