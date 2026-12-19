config: let
  media = config.sanctum.media;
  cfg = media.musicFetch;
in {
  inherit (media) mediaDir;
  inherit (cfg) reserveGiB qbittorrentPort peerPort soulseekPort;
  prowlarrPort = config.nixflix.prowlarr.config.hostConfig.port;
  lidarrPort = config.nixflix.lidarr.config.hostConfig.port;
  limits = {
    album = cfg.maxAlbums;
    song = cfg.maxTracks;
  };
}
