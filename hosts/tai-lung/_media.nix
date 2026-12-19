{
  config,
  lib,
  ...
}: {
  sanctum.media = {
    enable = true;
    configureApplications = false;
    requiredPaths = ["${config.sanctum.media.stateDir}/.enabled"];
    inaccessiblePaths = [
      "/srv/sonarr"
      "/srv/radarr"
      "/srv/lidarr"
      "/srv/prowlarr"
      "/srv/bazarr"
      "/srv/jellyfin"
      "/srv/qbittorrent"
      "/var/lib/private/jellyseerr"
      "/var/lib/private/prowlarr"
      "/srv/media/torrent"
    ];
    jellyfinAlias = "/srv/jellyfin";
    jellyfinAdmin = lib.mkDefault "server";
    uids = {
      sonarr = 274;
      radarr = 275;
      lidarr = 306;
      qbittorrent = 989;
      jellyfin = 990;
      bazarr = 991;
      prowlarr = 293;
      seerr = 262;
    };
    gids = {
      media = 987;
      prowlarr = 287;
      seerr = 250;
    };
  };
}
