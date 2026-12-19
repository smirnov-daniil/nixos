import ../_service.nix "jellystat" ({
  cfg,
  config,
  lib,
  pkgs,
  sanctum,
  ...
}: {
  imports = [../_credentials.nix];
  options.port = lib.mkOption {
    type = lib.types.port;
    default = 3003;
  };
  config = {
    sanctum.tcpPorts.jellystat = [cfg.port];
    sanctum.generatedCredentials.jwt = ["jellystat"];
    services.postgresql = {
      enable = true;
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

    systemd.services = {
      postgresql-setup.preStart = ''
        if [ "$(psql -X -d postgres -v ON_ERROR_STOP=1 -Atc "SELECT NOT EXISTS (SELECT FROM pg_database WHERE datname = 'jellystat')")" = t ]; then
          psql -X -d postgres -v ON_ERROR_STOP=1 -c 'CREATE DATABASE jellystat TEMPLATE template0'
        fi
      '';

      jellystat = {
        unitConfig.ConditionPathExists = sanctum.media.requiredPaths or [];
        wantedBy = ["multi-user.target"];
        after = ["postgresql-setup.service"];
        requires = ["postgresql-setup.service"];
        environment = {
          POSTGRES_USER = "jellystat";
          POSTGRES_DB = "jellystat";
          POSTGRES_IP = "/run/postgresql";
          POSTGRES_PORT = toString config.services.postgresql.settings.port;
          POSTGRES_PASSWORD = "";
          JS_PORT = toString cfg.port;
          JS_LISTEN_IP = "127.0.0.1";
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
      };
    };
  };
})
