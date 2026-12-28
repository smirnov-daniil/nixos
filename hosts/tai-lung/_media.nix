{
  config,
  lib,
  ...
}: let
  volumes = import ./_volumes.nix {inherit lib;};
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
  };
}
