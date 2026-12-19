config: let
  inherit (config) sanctum;
  monitor = name: title: path: let
    service = sanctum.services.${name} or {};
  in
    if service.enable or false
    then {${title} = [service.port path];}
    else {};
in {
  label = sanctum.displayName;
  port = config.services.uptime-kuma.settings.PORT;
  checks =
    monitor "jellyfin" "Jellyfin" "/health"
    // monitor "navidrome" "Navidrome" "/ping"
    // monitor "feishin" "Feishin" "/"
    // monitor "updaterr" "Updaterr" "/api/health"
    // monitor "radarr" "Radarr" "/ping"
    // monitor "sonarr" "Sonarr" "/ping"
    // monitor "lidarr" "Lidarr" "/ping"
    // monitor "prowlarr" "Prowlarr" "/ping"
    // monitor "jellyseerr" "Seerr" "/api/v1/status"
    // monitor "bazarr" "Bazarr" null
    // monitor "qbittorrent" "qBittorrent" null
    // (
      if config.services.scrutiny.enable
      then {Scrutiny = [config.services.scrutiny.settings.web.listen.port "/"];}
      else {}
    )
    // (
      if sanctum.jellystat.enable or false
      then {Jellystat = [sanctum.jellystat.port "/"];}
      else {}
    );
}
