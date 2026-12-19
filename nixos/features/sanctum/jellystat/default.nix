import ../_service.nix "jellystat" ({
  cfg,
  config,
  lib,
  pkgs,
  sanctum,
  ...
}: let
  database = "jellystat";
  pg = import ../_postgresql.nix {
    inherit config lib;
    name = database;
  };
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
      pg.socketCheck
    ];
    sanctum.tcpPorts.jellystat = [cfg.port];
    sanctum.generatedCredentials.jwt = ["jellystat"];
    services.postgresql = pg.setup;
    system.switch.inhibitors = pg.inhibitors;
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
        POSTGRES_IP = pg.socket;
        POSTGRES_PORT = pg.port;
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
