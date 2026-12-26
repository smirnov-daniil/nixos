{
  config,
  lib,
  ...
}: let
  volumes = import ../../nixos/hosts/tai-lung/_volumes.nix {inherit lib;};
in {
  sanctum.services = lib.mkIf config.sanctum.media.enable (lib.genAttrs [
    "bazarr"
    "jellyfin"
    "jellyseerr"
    "lidarr"
    "prowlarr"
    "qbittorrent"
    "radarr"
    "sonarr"
  ] (_: {allowedNetworks = lib.mkDefault [];}));

  sanctum.media = {
    enable = true;
    configureApplications = false;
    requiredPaths = lib.optional config.sanctum.media.enable "${config.sanctum.media.stateDir}/.enabled";
    inaccessiblePaths =
      (builtins.attrValues (removeAttrs volumes ["backups" "media"]))
      ++ [
        "/srv/lidarr"
        "/var/lib/private/jellyseerr"
        "/var/lib/private/prowlarr"
        "${config.sanctum.media.mediaDir}/torrent"
      ];
    jellyfinAlias = volumes.jellyfin;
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
