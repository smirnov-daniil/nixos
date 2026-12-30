config: let
  inherit (config) sanctum;
  target = title: path: port: {
    name = "${sanctum.displayName} / ${title}";
    inherit port;
    hostname = "127.0.0.1";
    type =
      if path == null
      then "port"
      else "http";
    url = "http://127.0.0.1:${toString port}${
      if path == null
      then "/"
      else path
    }";
  };
  monitor = name: makeTarget: let
    service = sanctum.services.${name} or {};
  in
    if service.enable or false
    then makeTarget service.port
    else null;
in {
  port = config.services.uptime-kuma.settings.PORT;
  defaults = {
    method = "GET";
    interval = 120;
    retryInterval = 30;
    maxretries = 2;
    timeout = 15;
    notificationIDList = {};
    accepted_statuscodes = ["200-299"];
    conditions = [];
  };
  checks =
    builtins.mapAttrs monitor {
      jellyfin = target "Jellyfin" "/health";
      navidrome = target "Navidrome" "/ping";
      feishin = target "Feishin" "/";
      updaterr = target "Updaterr" "/api/health";
      radarr = target "Radarr" "/ping";
      sonarr = target "Sonarr" "/ping";
      lidarr = target "Lidarr" "/ping";
      prowlarr = target "Prowlarr" "/ping";
      jellyseerr = target "Seerr" "/api/v1/status";
      bazarr = target "Bazarr" null;
      qbittorrent = target "qBittorrent" null;
    }
    // {
      scrutiny =
        if config.services.scrutiny.enable
        then target "Scrutiny" "/" config.services.scrutiny.settings.web.listen.port
        else null;
      jellystat =
        if sanctum.jellystat.enable or false
        then target "Jellystat" "/" sanctum.jellystat.port
        else null;
    };
}
