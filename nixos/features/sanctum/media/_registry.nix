{
  config,
  lib,
  ...
}: let
  inherit (config) nixflix sanctum;
  entry = port: description: {
    inherit port description;
  };
  apps = {
    bazarr = entry config.services.bazarr.settings.general.port "Subtitle manager";
    jellyfin = entry nixflix.jellyfin.network.internalHttpPort "Self-hosted media server";
    jellyseerr = entry nixflix.seerr.port "Media request manager";
    lidarr = entry nixflix.lidarr.config.hostConfig.port "Music collection manager";
    prowlarr = entry nixflix.prowlarr.config.hostConfig.port "Indexer manager";
    qbittorrent = entry nixflix.torrentClients.qbittorrent.webuiPort "Bit Torrent Client";
    radarr = entry nixflix.radarr.config.hostConfig.port "Movie collection manager";
    sonarr = entry nixflix.sonarr.config.hostConfig.port "TV show manager";
  };
  homepageDescriptions = {
    jellyseerr = "Media request and discovery manager";
    prowlarr = "PVR indexer manager";
    sonarr = "TV show collection manager";
  };
in {
  config.sanctum.services = lib.mkIf sanctum.media.enable (lib.mapAttrs (name: app:
    app
    // {
      enable = true;
      domain = "${name}.${sanctum.domain}";
      homepage = {
        enable = true;
        category = "Media";
        description = homepageDescriptions.${name} or app.description;
      };
    })
  apps);
}
