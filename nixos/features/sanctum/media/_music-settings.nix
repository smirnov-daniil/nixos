{
  config,
  lib,
}: let
  layout = import ./_layout.nix {inherit config lib;};
  media = config.sanctum.media;
  cfg = media.musicFetch;
in {
  inherit (media) mediaDir;
  inherit (cfg) reserveGiB qbittorrentPort peerPort soulseekPort;
  prowlarrPort = layout.ports.prowlarr;
  lidarrPort = layout.ports.lidarr;
  limits = {
    album = cfg.maxAlbums;
    song = cfg.maxTracks;
  };
}
