{
  config,
  lib,
  pkgs,
}: let
  layout = import ./_layout.nix {inherit config lib;};
  media = config.sanctum.media;
  cfg = media.musicFetch;
  inherit (layout) downloaderPaths;
  host = "127.0.0.1";
  username = "local";
  completedTracks = "${downloaderPaths.tai-soul}/done";
  albumSettings = lib.generators.toINI {} {
    Preferences = {
      "WebUI\\Address" = host;
      "WebUI\\Username" = username;
      "WebUI\\Password_PBKDF2" = ''"@ByteArray(@PASSWORD@)"'';
      "WebUI\\LocalHostAuth" = true;
      "WebUI\\UPnP" = false;
    };
    Network.PortForwardingEnabled = false;
    BitTorrent = {
      "Session\\DefaultSavePath" = downloaderPaths.tai-albums;
      "Session\\DHTEnabled" = false;
      "Session\\PeXEnabled" = false;
      "Session\\LSDEnabled" = false;
      "Session\\BTProtocol" = "TCP";
      "Session\\MaxActiveDownloads" = 2;
      "Session\\QueueingSystemEnabled" = true;
    };
  };
in {
  clients.tai-albums = {
    environment.QBITTORRENT_TEMPLATE = pkgs.writeText "music-qBittorrent.ini" albumSettings;
    arguments = [
      "--webui-port=${toString cfg.qbittorrentPort}"
      "--torrenting-port=${toString cfg.peerPort}"
    ];
  };
  clients.tai-soul = {
    environment = {
      SLSKD_USERNAME = username;
      SLSKD_HTTP_IP_ADDRESS = host;
      SLSKD_HTTP_PORT = toString cfg.soulseekPort;
      SLSKD_NO_HTTPS = "true";
      SLSKD_SLSK_LISTEN_IP_ADDRESS = host;
      SLSKD_SLSK_LISTEN_PORT = toString cfg.soulseekPeerPort;
      SLSKD_DOWNLOADS_DIR = completedTracks;
      SLSKD_INCOMPLETE_DIR = "${downloaderPaths.tai-soul}/partial";
      SLSKD_NO_VERSION_CHECK = "true";
      SLSKD_NO_DISK_LOGGER = "true";
    };
    arguments = [];
  };
  worker = {
    inherit (media) mediaDir;
    inherit (layout) yandexTarget;
    inherit completedTracks username;
    albumDownloads = downloaderPaths.tai-albums;
    library = layout.roots.lidarr;
    likesFile = "${layout.serviceState.tai-yandex-music}/likes.csv";
    state = layout.serviceState.tai-music-fetch;
    indexers = lib.concatMap (key: media.prowlarr.indexers.${key} or []) cfg.albumIndexers;
    inherit (cfg) maxLikesAgeHours reserveGiB minAlbumTracks;
    qbittorrentUrl = "http://${host}:${toString cfg.qbittorrentPort}/";
    soulseekUrl = "http://${host}:${toString cfg.soulseekPort}/api/v0/";
    prowlarrUrl = layout.url "prowlarr";
    prowlarrApi = layout.api.prowlarr;
    lidarrApi = layout.api.lidarr;
    limits = {
      album = cfg.maxAlbums;
      song = cfg.maxTracks;
    };
    search = cfg.search;
  };
}
