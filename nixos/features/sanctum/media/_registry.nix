{
  config,
  lib,
  ...
}: let
  layout = import ./_layout.nix {inherit config lib;};
  descriptions = {
    bazarr = "Subtitle manager";
    jellyfin = "Self-hosted media server";
    seerr = "Media request manager";
    lidarr = "Music collection manager";
    prowlarr = "Indexer manager";
    qbittorrent = "Bit Torrent Client";
    radarr = "Movie collection manager";
    sonarr = "TV show manager";
  };
  homepageDescriptions = {
    seerr = "Media request and discovery manager";
    prowlarr = "PVR indexer manager";
    sonarr = "TV show collection manager";
  };
  entry = name: port:
    lib.nameValuePair (layout.alias name) {
      enable = true;
      inherit port;
      description = descriptions.${name};
      homepage = {
        enable = true;
        category = "Media";
        description = homepageDescriptions.${name} or descriptions.${name};
      };
    };
in {
  config.sanctum.services = lib.mkIf config.sanctum.media.enable (lib.mapAttrs' entry layout.ports);
}
