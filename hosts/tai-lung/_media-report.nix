{
  config,
  lib,
  pkgs,
  ...
}: let
  socks = config.services.browsec-headless.socks;
  telegram = false;
  apps = ["sonarr" "radarr" "lidarr"];
  ports = lib.genAttrs apps (app: config.nixflix.${app}.config.hostConfig.port);
in {
  systemd.services.tai-media-report = {
    startAt = "*-*-* *:0/10:00";
    unitConfig.ConditionPathExists = ["${config.sanctum.media.stateDir}/.enabled"];
    path = [pkgs.curl pkgs.systemd];
    environment.TELEGRAM_ENABLED =
      if telegram
      then "1"
      else "0";
    serviceConfig = {
      Type = "oneshot";
      DynamicUser = true;
      StateDirectory = "tai-media-report";
      StateDirectoryMode = "0700";
      ExecStart = "${pkgs.python3}/bin/python3 -I -B ${./media/report.py} ${toString config.sanctum.updaterr.port} socks5h://${socks.address}:${toString socks.port} '${builtins.toJSON ports}'";
      LoadCredential = map (app: "${app}.xml:${config.sanctum.media.stateDir}/${app}/config.xml") apps;
      LoadCredentialEncrypted = lib.optional telegram "telegram:/var/lib/tai-media-keys/telegram";
      PrivateTmp = true;
      ProtectSystem = "strict";
      NoNewPrivileges = true;
    };
  };
}
