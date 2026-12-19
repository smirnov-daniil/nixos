{
  config,
  lib,
}: let
  layout = import ./_layout.nix {inherit config lib;};
  media = config.sanctum.media;
  cfg = media.musicFetch;
in {
  inherit (media) mediaDir;
  inherit (layout) downloaderPaths yandexTarget;
  library = layout.roots.lidarr;
  likesFile = "${layout.serviceState.tai-yandex-music}/likes.csv";
  state = layout.serviceState.tai-music-fetch;
  inherit (cfg) indexers maxLikesAgeHours reserveGiB qbittorrentPort peerPort soulseekPort soulseekPeerPort;
  prowlarrPort = layout.ports.prowlarr;
  prowlarrApi = layout.api.prowlarr;
  lidarrApi = layout.api.lidarr;
  limits = {
    album = cfg.maxAlbums;
    song = cfg.maxTracks;
  };
}
