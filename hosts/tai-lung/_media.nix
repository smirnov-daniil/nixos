{
  config,
  lib,
  ...
}: let
  inherit (config.sanctum.media) stateDir mediaDir;
  daemons = ["sonarr" "radarr" "lidarr" "prowlarr" "bazarr" "jellyfin" "seerr" "qbittorrent"];
  oldDirs = map (name: "/srv/${name}") (lib.remove "seerr" daemons);
  gate = "${stateDir}/.enabled";
  libraries = lib.genAttrs ["lidarr" "sonarr" "radarr"] (name: lib.head config.nixflix.${name}.mediaDirs);
  writable =
    lib.mapAttrs (_: _: [mediaDir]) libraries
    // {
      qbittorrent = [config.nixflix.torrentClients.qbittorrent.downloadsDir];
      bazarr = [libraries.sonarr libraries.radarr];
    };
in {
  sanctum.media = {
    enable = true;
    configureApplications = false;
    resumeStorage = "Legacy";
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

  systemd.services = lib.mkMerge [
    (lib.genAttrs (daemons ++ ["nixflix-setup-dirs"]) (_: {
      unitConfig.ConditionPathExists = gate;
    }))
    (lib.genAttrs daemons (name: {
      serviceConfig = {
        InaccessiblePaths = map (path: "-${path}") (
          (
            if name == "jellyfin"
            then lib.remove "/srv/jellyfin" oldDirs
            else oldDirs
          )
          ++ ["/var/lib/private/jellyseerr" "/var/lib/private/prowlarr" "${mediaDir}/torrent"]
        );
        ProtectSystem = lib.mkForce "strict";
        PrivateTmp = lib.mkForce "disconnected";
        ReadWritePaths = lib.mkIf (name != "seerr") (
          ["${stateDir}/${name}"]
          ++ lib.optional (name == "jellyfin") "/srv/jellyfin"
          ++ (writable.${name} or [])
        );
        ReadOnlyPaths =
          if libraries ? ${name}
          then lib.remove libraries.${name} (lib.attrValues libraries)
          else [mediaDir];
      };
    }))
    {
      jellyfin.serviceConfig.BindPaths = ["${stateDir}/jellyfin:/srv/jellyfin"];
      nixflix-setup-dirs.unitConfig.AssertFileNotEmpty = map (path: "${stateDir}/${path}") [
        "sonarr/config.xml"
        "radarr/config.xml"
        "lidarr/config.xml"
        "prowlarr/config.xml"
        "jellyfin/config/system.xml"
        "seerr/db/db.sqlite3"
        "bazarr/db/bazarr.db"
        "bazarr/config/config.yaml"
        ".qbittorrent-webui"
      ];
    }
  ];
}
