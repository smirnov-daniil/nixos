import ../_service.nix "jellystat" ({
  cfg,
  config,
  lib,
  pkgs,
  sanctum,
  ...
}: let
  database = "jellystat";
  pg = config.services.postgresql;
  socket = "/run/postgresql";
in {
  imports = [../_credentials.nix];
  options = {
    package = lib.mkPackageOption pkgs "jellystat" {};
    port = lib.mkOption {
      type = lib.types.port;
      default = 3003;
    };
  };
  config = {
    assertions = [
      {
        assertion = !config.services.jellystat.enable;
        message = "Use one Jellystat instance. The Sanctum service reads its encrypted JWT from systemd.";
      }
      {
        assertion = lib.elem socket (map lib.trim (lib.splitString "," (pg.settings.unix_socket_directories or socket)));
        message = "sanctum.jellystat needs the local PostgreSQL socket at ${socket}.";
      }
    ];
    sanctum.tcpPorts.jellystat = [cfg.port];
    sanctum.generatedCredentials.jwt = ["jellystat"];
    services.postgresql = {
      enable = true;
      ensureDatabases = [database];
      ensureUsers = [
        {
          name = database;
          ensureDBOwnership = true;
        }
      ];
    };
    users.groups.${database} = {};
    users.users.${database} = {
      isSystemUser = true;
      group = database;
    };

    systemd.services.jellystat = {
      unitConfig.ConditionPathExists = sanctum.media.requiredPaths or [];
      wantedBy = ["multi-user.target"];
      after = ["postgresql.target"];
      requires = ["postgresql.target"];
      environment = {
        POSTGRES_USER = database;
        POSTGRES_DB = database;
        POSTGRES_IP = socket;
        POSTGRES_PORT = toString pg.settings.port;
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
        exec ${lib.getExe cfg.package}
      '';
      serviceConfig = {
        User = database;
        Group = database;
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
})
