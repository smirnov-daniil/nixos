{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (config) sanctum;
  media = sanctum.media;
  cfg = media.report;
  layout = import ./_layout.nix {inherit config lib;};
  apps = layout.libraries;
  socks = config.services.browsec-headless.socks;
  watched = lib.filter (name: config.systemd.services.${name}.enable or false);
  jobs = watched ["tai-beets" "recyclarr" "restic-backups-tai-media" "scrutiny-collector" "tai-music-fetch" "tai-yandex-music"];
  timers = map (name: "${name}.timer") (lib.filter (name: config.systemd.timers.${name}.enable or false) jobs);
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
    api = lib.getAttrs apps layout.api;
    active =
      watched (layout.daemons
        ++ [
          "browsec-headless"
          "browsec-tun"
          "browsec-guard"
          "navidrome"
          "flaresolverr"
          "updaterr"
          "uptime-kuma"
          "trackfs"
          "jellystat"
          "scrutiny"
          "unpackerr"
        ]
        ++ layout.downloaders)
      ++ timers;
    inherit jobs;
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
      LoadCredential = layout.xmlCredentials apps;
      LoadCredentialEncrypted = lib.optional cfg.telegram "telegram:${sanctum.credentialDirectory}/telegram";
      PrivateTmp = true;
      ProtectSystem = "strict";
      NoNewPrivileges = true;
    };
  };
}
