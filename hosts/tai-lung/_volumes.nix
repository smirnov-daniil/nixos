{lib}: let
  names = ["backups" "bazarr" "jellyfin" "media" "prowlarr" "qbittorrent" "radarr" "sonarr"];
in
  lib.genAttrs names (name: "/srv/${name}")
