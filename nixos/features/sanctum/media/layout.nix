{
  config,
  lib,
}: let
  inherit (config) nixflix;
  media = config.sanctum.media;
  inherit (media) mediaDir stateDir;
  video = {
    radarr = "movies";
    sonarr = "tv";
  };
  folders = video // {lidarr = "music";};
  videos = builtins.attrNames video;
  libraries = videos ++ ["lidarr"];
  arr = libraries ++ ["prowlarr"];
  daemons = arr ++ ["jellyfin" "seerr" "bazarr" "qbittorrent"];
  roots = lib.mapAttrs (_: folder: "${mediaDir}/${folder}") folders;
  categories = folders // {prowlarr = "prowlarr";};
  downloads = "${mediaDir}/downloads";
  torrent = "${downloads}/torrent";
  paths = lib.genAttrs (builtins.attrValues categories) (category: "${torrent}/${category}");
  state = lib.genAttrs daemons (name: "${stateDir}/${name}");
  xml = name: "${state.${name}}/config.xml";
  credential = name:
    if media.configureApplications
    then config.sops.templates."media-${name}.xml".path
    else xml name;
  ports =
    lib.genAttrs arr (name: nixflix.${name}.config.hostConfig.port)
    // {
      bazarr = config.services.bazarr.settings.general.port;
      jellyfin = nixflix.jellyfin.network.internalHttpPort;
      qbittorrent = nixflix.torrentClients.qbittorrent.webuiPort;
      seerr = nixflix.seerr.port;
    };
  url = name: "http://127.0.0.1:${toString ports.${name}}";
  api = lib.genAttrs arr (name: "${url name}/api/${nixflix.${name}.config.apiVersion}");
  serviceState = lib.genAttrs (builtins.attrNames downloaderPaths ++ ["tai-yandex-music" "tai-music-fetch" "tai-beets" "updaterr"]) (name: "/var/lib/${name}");
  fetch = media.musicFetch;
  downloaders = lib.optionals (media.enable && fetch.enable) (
    lib.optional (fetch.maxAlbums > 0) "tai-albums"
    ++ lib.optional (fetch.maxTracks > 0) "tai-soul"
  );
  downloaderPaths = lib.genAttrs ["tai-albums" "tai-soul"] (name: "${likes}/${name}");
  likes = "${mediaDir}/likes";
  qbData = "${state.qbittorrent}/qBittorrent/data";
  trackfs = {
    mount = "/run/trackfs/view";
    ready = "/run/trackfs/ready";
    catalogs = "${stateDir}/trackfs";
  };
in {
  inherit qbData arr videos libraries daemons roots categories downloads torrent paths state ports trackfs xml url api serviceState downloaders likes;
  inherit downloaderPaths;
  privateNetworks = ["10.0.0.0/8" "172.16.0.0/12" "192.168.0.0/16" "fc00::/7"];
  yandexTarget = "${roots.lidarr}/Yandex";
  playlists = "${roots.lidarr}/Playlists";
  navidromeDatabase = "${config.services.navidrome.settings.DataFolder or "/var/lib/navidrome"}/navidrome.db";
  beetsDatabase = "${serviceState.tai-beets}/library.db";
  videoLibraries = builtins.attrNames (lib.filterAttrs (_: library: library != null && lib.elem library.collectionType ["movies" "tvshows" "mixed"]) nixflix.jellyfin.libraries);
  searchers = arr ++ ["bazarr" "seerr"];
  alias = name:
    if name == "seerr"
    then "jellyseerr"
    else name;
  xmlCredentials = map (name: "${name}.xml:${credential name}");
  databases =
    lib.genAttrs arr (name: "${state.${name}}/${name}.db")
    // lib.optionalAttrs (media.resumeStorage == "SQLite") {qbittorrent = "${qbData}/torrents.db";}
    // {
      jellyfin = "${state.jellyfin}/data/data/jellyfin.db";
      bazarr = "${state.bazarr}/db/bazarr.db";
      seerr = "${state.seerr}/db/db.sqlite3";
    };
  jellyfinSystem = "${state.jellyfin}/config/system.xml";
  seerrSettings = "${state.seerr}/settings.json";
  bazarrSettings = "${state.bazarr}/config/config.yaml";
  webui = "${stateDir}/.qbittorrent-webui";
  folder = name: paths.${categories.${name}};
  music =
    if media.trackfs.enable
    then trackfs.mount
    else roots.lidarr;
  setup = "nixflix-setup-dirs.service";
}
