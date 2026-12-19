{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (config) sanctum;
  media = sanctum.media;
  cfg = media.report;
  apps = ["sonarr" "radarr" "lidarr"];
  socks = config.services.browsec-headless.socks;
  watched = lib.filter (name: config.systemd.services.${name}.enable or false);
  settings = pkgs.writeText "media-report.json" (builtins.toJSON {
    inherit (media) mediaDir;
    inherit (sanctum) displayName;
    proxy =
      if media.browsec.enable or false
      then "socks5h://${socks.address}:${toString socks.port}"
      else null;
    updaterr =
      if sanctum.updaterr.enable or false
      then sanctum.updaterr.port
      else null;
    scrutiny =
      if config.services.scrutiny.enable
      then config.services.scrutiny.settings.web.listen.port
      else null;
    ports = lib.genAttrs apps (app: config.nixflix.${app}.config.hostConfig.port);
    active = watched [
      "jellyfin"
      "sonarr"
      "radarr"
      "lidarr"
      "prowlarr"
      "qbittorrent"
      "bazarr"
      "seerr"
      "browsec-tun"
      "browsec-guard"
      "navidrome"
      "trackfs"
      "jellystat"
      "scrutiny"
      "unpackerr"
    ];
    jobs = watched ["tai-beets" "recyclarr" "restic-backups-tai-media" "scrutiny-collector"];
  });
in {
  options.sanctum.media.report = {
    enable = lib.mkEnableOption "media health reports";
    telegram = lib.mkEnableOption "Telegram delivery using the local encrypted credential";
    schedule = lib.mkOption {
      type = lib.types.str;
      default = "*-*-* *:0/10:00";
    };
  };

  config.systemd.services.tai-media-report = lib.mkIf (media.enable && cfg.enable) {
    startAt = cfg.schedule;
    unitConfig.ConditionPathExists = media.requiredPaths;
    path = [pkgs.curl pkgs.systemd];
    environment.TELEGRAM_ENABLED =
      if cfg.telegram
      then "1"
      else "0";
    serviceConfig = {
      Type = "oneshot";
      DynamicUser = true;
      StateDirectory = "tai-media-report";
      StateDirectoryMode = "0700";
      ExecStart = "${pkgs.python3}/bin/python3 -I -B ${./report.py} ${settings}";
      LoadCredential = map (app: "${app}.xml:${media.stateDir}/${app}/config.xml") apps;
      LoadCredentialEncrypted = lib.optional cfg.telegram "telegram:/var/lib/tai-media-keys/telegram";
      PrivateTmp = true;
      ProtectSystem = "strict";
      NoNewPrivileges = true;
    };
  };
}
