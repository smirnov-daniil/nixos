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
  trackfs = {
    mount = "/run/trackfs/view";
    ready = "/run/trackfs/ready";
    catalogs = "${stateDir}/trackfs";
  };
in {
  inherit arr videos libraries daemons roots categories downloads torrent paths state ports trackfs xml;
  searchers = arr ++ ["bazarr" "seerr"];
  alias = name:
    if name == "seerr"
    then "jellyseerr"
    else name;
  xmlCredentials = map (name: "${name}.xml:${credential name}");
  databases =
    lib.genAttrs arr (name: "${state.${name}}/${name}.db")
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
  downloaders = ["tai-albums" "tai-soul"];
}
