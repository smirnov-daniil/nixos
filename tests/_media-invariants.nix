{
  self,
  lib,
  system,
}: let
  evaluate = module:
    (lib.nixosSystem {
      inherit system;
      modules = [
        self.nixosModules.sanctum
        self.nixosModules.sanctum-media
        ./_media-fixture.nix
        {
          boot.isContainer = true;
          system.stateVersion = "25.05";
          nixpkgs.config.allowUnfree = true;
          sanctum = {
            domain = "example.org";
            nginx.enable = true;
            homepage.enable = true;
          };
        }
        module
      ];
    }).config;
  local = evaluate {
    imports = [./_media-existing.nix];
    sanctum.media.backup = {
      enable = true;
      mountPoint = "/backup";
    };
    sanctum.media.resumeStorage = "SQLite";
    sanctum.jellystat.enable = true;
    services.postgresql.settings.port = 15432;
    sanctum.media.trackfs = {
      enable = true;
      folder = "Images";
      strictLidarr = false;
    };
  };
  managed = evaluate {
    sanctum.media = {
      mediaDir = "/mnt/media";
      stateDir = "/var/lib/test-media";
      report.enable = true;
      yandexMusic = {
        enable = true;
        user = "operator";
      };
      unpackerr.enable = true;
      recyclarr = {
        enable = true;
        profileName = "Example";
        profiles = lib.genAttrs ["radarr" "sonarr"] (_: "00000000000000000000000000000000");
      };
      backup = {
        enable = true;
        mountPoint = "/mnt/backup";
      };
    };
    users.users.operator.isNormalUser = true;
    sanctum.updaterr.enable = true;
    fileSystems."/mnt/media" = {
      fsType = "btrfs";
      device = "/dev/fixture";
      options = ["subvol=/collection/a"];
    };
    nixflix = {
      jellyfin.network.internalHttpPort = 18096;
      seerr.port = 15055;
      torrentClients.qbittorrent.webuiPort = 18888;
      sonarr.config.hostConfig.port = 18989;
    };
  };
  bad = evaluate {
    nixflix.sonarr.settings.server.port = 18888;
    nixflix.radarr.config.hostConfig.urlBase = "/movies";
    sanctum.updaterr.enable = true;
    sanctum.updaterr.sonarr.port = 11111;
    sanctum.media.stateDir = "/srv/media/private";
    fileSystems."/srv/media" = {
      fsType = "btrfs";
      device = "/dev/example";
      options = ["subvol=wrong"];
    };
    sanctum.media.subvolume = "expected";
    sanctum.media.uids.lidaar = 413;
    sanctum.media.gids.unused = 414;
    nixflix.lidarr.config.metadataProfiles = [
      {
        name = "Albums";
        primaryAlbumTypes.enableAlbum = true;
        releaseStatuses.enableOfficial = true;
      }
    ];
    sanctum.media.preferences.applications = ["jellyfin"];
    nixflix.jellyfin.plugins."Intro Skipper".package = null;
    sanctum.media.trackfs = {
      enable = true;
      folder = "..";
    };
  };
  rejected = message: lib.any (check: !check.assertion && lib.hasInfix message check.message) bad.assertions;
  enabled = cfg: builtins.attrNames (lib.filterAttrs (_: srv: srv.enable && srv.homepage.enable) cfg.sanctum.services);
  dashboard = lib.mergeAttrsList (lib.concatMap (group: group.Media or []) managed.services.homepage-dashboard.services);
  ids = (import ./_media-fixture.nix).sanctum.media.uids;
  template = managed.sops.templates."qBittorrent.conf";
  inherit (managed) nixflix;
  services = ["bazarr" "jellyfin" "jellyseerr" "lidarr" "prowlarr" "qbittorrent" "radarr" "sonarr"];
  daemons = ["seerr"] ++ lib.remove "jellyseerr" services;
  port = name: managed.sanctum.services.${name}.port;
  proxy = name: managed.services.nginx.virtualHosts."${name}.example.org".locations."/".proxyPass;
  localUnit = name: local.systemd.units."${name}.service";
  disabled = name: let unit = localUnit name; in !unit.enable && unit.wantedBy == [] && unit.requiredBy == [];
  guarded = name: let
    unit = (localUnit name).text;
  in
    lib.hasInfix "AssertPathIsMountPoint=/srv/media" unit
    && lib.hasInfix "ConditionPathExists=/var/lib/sanctum-media/.enabled" unit
    && !lib.hasInfix "AssertPathIsMountPoint=/srv/qbittorrent" unit;
  cats = {
    sonarr = "tv";
    radarr = "movies";
    lidarr = "music";
    prowlarr = "prowlarr";
  };
  matching = name: let
    category = cats.${name};
  in
    nixflix.downloadarr.qbittorrent.categories.${name}
    == category
    && nixflix.torrentClients.qbittorrent.categories.${category} == "/mnt/media/downloads/torrent/${category}"
    && lib.hasInfix "\"${category}\"" managed.systemd.services."${name}-downloadclients".script;
in
  assert builtins.all (c: builtins.all (check: check.assertion) c.assertions) [local managed];
  assert rejected "separate the media";
  assert rejected "subvol=expected";
  assert rejected "requires application-owned state";
  assert rejected "uids.lidaar";
  assert rejected "gids.unused";
  assert !managed.systemd.units."lidarr-metadataprofiles.service".enable;
  assert bad.systemd.units."lidarr-metadataprofiles.service".enable;
  assert rejected "stay inside the music library";
  assert lib.hasInfix "-trackfs-lidarr/bin/Lidarr" local.systemd.services.lidarr.serviceConfig.ExecStart;
  assert lib.hasInfix "--folder=Images" local.systemd.services.trackfs.serviceConfig.ExecStart;
  assert lib.elem "trackfs.service" local.systemd.services.lidarr.wants;
  assert !(lib.elem "trackfs.service" local.systemd.services.lidarr.bindsTo);
  assert rejected "nixflix.sonarr.config.hostConfig.port";
  assert rejected "nixflix.radarr.config.hostConfig.port";
  assert rejected "use the same directories and ports";
  assert rejected "no packaged Intro Skipper";
  assert managed.sanctum.media.subvolume == "collection/a";
  assert !lib.hasInfix "jellyfin-index.html" managed.systemd.units."jellyfin.service".text;
  assert managed.sanctum.media.prowlarr.flareSolverrIndexers == [] && managed.sanctum.media.preferences.applications == [];
  assert managed.sanctum.media.configureApplications && !local.sanctum.media.configureApplications;
  assert managed.sanctum.media.resumeStorage == "Legacy";
  assert managed.system.switch.inhibitors."sanctum.media.resumeStorage" == "Legacy";
  assert local.system.switch.inhibitors."sanctum.media.resumeStorage" == "SQLite";
  assert managed.system.switch.inhibitors."sanctum.media.owner.jellyfin" == "990:987";
  assert managed.system.switch.inhibitors."sanctum.media.stateDir" == "/var/lib/test-media";
  assert !(managed.system.switch.inhibitors ? "sanctum.media.savedConnections.sonarr");
  assert local.system.switch.inhibitors."sanctum.media.savedConnections.sonarr" == toString local.nixflix.sonarr.config.hostConfig.port;
  assert !(local.system.switch.inhibitors ? "sanctum.media.savedConnections.bazarr");
  assert !managed.systemd.units."prowlarr-indexers.service".enable;
  assert managed.systemd.units."lidarr-config.service".enable;
  assert lib.hasInfix "AssertPathExists=!/var/lib/test-media/.qbittorrent-webui" managed.systemd.units."nixflix-setup-dirs.service".text;
  assert enabled local == services && enabled managed == lib.sort builtins.lessThan (services ++ ["updaterr"]);
  assert managed.sanctum.updaterr.qbitPort == 18888 && managed.sanctum.updaterr.sonarr.port == 18989;
  assert lib.all (name: let
    template = managed.sops.templates."media-${name}.xml";
    credential = "${name}.xml:${template.path}";
  in
    template.owner
    == "root"
    && template.mode == "0400"
    && lib.hasInfix managed.sops.placeholder."media/${name}/api" template.content
    && lib.elem credential managed.systemd.services.updaterr.serviceConfig.LoadCredential
    && lib.elem credential managed.systemd.services.unpackerr.serviceConfig.LoadCredential
    && lib.elem credential managed.systemd.services.tai-media-report.serviceConfig.LoadCredential)
  ["radarr" "sonarr"];
  assert managed.sanctum.updaterr.mediaDir == "/mnt/media" && managed.sanctum.updaterr.radarr.dataDir == "/var/lib/test-media/radarr";
  assert !(managed.systemd.services ? trackfs) && !(managed.systemd.services ? tai-music-fetch);
  assert !lib.elem "trackfs.service" managed.systemd.services.tai-yandex-music.requires;
  assert lib.hasSuffix "sync /mnt/media/music/Playlists /mnt/media/music" managed.systemd.services.tai-yandex-music.serviceConfig.ExecStart;
  assert managed.systemd.services.tai-yandex-music.serviceConfig.User == "operator";
  assert !local.services.unpackerr.enable && !local.services.recyclarr.enable;
  assert managed.services.recyclarr.configuration.sonarr.media-sonarr.base_url == "http://127.0.0.1:18989";
  assert managed.services.recyclarr.configuration.sonarr.media-sonarr.api_key._secret == managed.sops.secrets."media/sonarr/api".path;
  assert !lib.hasInfix "arr-client.py" managed.systemd.units."recyclarr.service".text;
  assert (lib.head managed.services.unpackerr.settings.sonarr).paths == ["/mnt/media/downloads/torrent/tv"];
  assert (lib.head managed.services.unpackerr.settings.sonarr).url == "http://127.0.0.1:18989";
  assert !(managed.systemd.services ? tai-beets);
  assert managed.services.restic.backups.tai-media.repository == "/mnt/backup/tai-media";
  assert lib.elem "/var/lib/sanctum-media/.qbittorrent-webui" local.services.restic.backups.tai-media.paths;
  assert !lib.elem "/var/lib/sanctum-media/.enabled" local.services.restic.backups.tai-media.paths;
  assert !lib.elem "/var/lib/test-media/.qbittorrent-webui" managed.services.restic.backups.tai-media.paths;
  assert lib.hasInfix "qBittorrent/data/torrents.db" (localUnit "nixflix-setup-dirs").text;
  assert lib.hasInfix "/var/lib/tai-yandex-music" managed.services.restic.backups.tai-media.dynamicFilesFrom;
  assert !lib.hasInfix "ledger.json" managed.services.restic.backups.tai-media.dynamicFilesFrom;
  assert !lib.hasInfix "tai-yandex-music" local.services.restic.backups.tai-media.dynamicFilesFrom;
  assert !lib.elem "postgresql.target" managed.systemd.services.restic-backups-tai-media.requires;
  assert lib.elem "postgresql.target" local.systemd.services.restic-backups-tai-media.requires;
  assert lib.elem "postgresql-setup.service" local.systemd.targets.postgresql.requires;
  assert local.systemd.services.jellystat.environment.POSTGRES_PORT == "15432";
  assert lib.hasInfix "-h /run/postgresql -p 15432 -Fc jellystat" local.services.restic.backups.tai-media.backupPrepareCommand;
  assert managed.systemd.services.restic-backups-tai-media.unitConfig.AssertPathIsMountPoint == "/mnt/backup";
  assert !(lib.elem "/var/lib/test-media/trackfs" managed.services.restic.backups.tai-media.paths);
  assert managed.systemd.services.tai-media-report.environment.TELEGRAM_ENABLED == "0";
  assert managed.systemd.services.tai-media-report.serviceConfig.LoadCredentialEncrypted == [];
  assert !lib.hasInfix ".enabled" managed.systemd.units."tai-media-report.service".text;
  assert managed.sanctum.media.requiredPaths == [] && managed.sanctum.media.jellyfinAlias == null;
  assert !lib.hasInfix ".enabled" managed.systemd.units."nixflix-setup-dirs.service".text;
  assert lib.all (name: dashboard.${name}.href == "https://${name}.example.org") services;
  assert lib.all (name: proxy name == "http://127.0.0.1:${toString (port name)}" && !(builtins.elem (port name) managed.networking.firewall.allowedTCPPorts)) services;
  assert lib.all (name: !(builtins.hasAttr "sanctum-${name}" self.nixosModules)) services;
  assert dashboard.sonarr.siteMonitor == dashboard.sonarr.href;
  assert dashboard.sonarr.icon == "sonarr.svg" && !(dashboard.sonarr ? widget);
  assert port "sonarr" == 18989 && !nixflix.sonarr.openFirewall;
  assert nixflix.jellyfin.network.internalHttpPort == 18096 && port "jellyfin" == 18096;
  assert nixflix.seerr.port == 15055 && port "jellyseerr" == 15055;
  assert managed.services.qbittorrent.webuiPort == 18888 && port "qbittorrent" == 18888;
  assert lib.all (n: managed.users.users.${n}.uid == ids.${n}) (builtins.attrNames ids);
  assert managed.users.groups.media.gid == 987;
  assert lib.all guarded (daemons ++ ["nixflix-setup-dirs"]);
  assert lib.elem "-/srv/lidarr" local.systemd.services.bazarr.serviceConfig.InaccessiblePaths;
  assert lib.all disabled ["jellyfin-api-key" "jellyfin-libraries" "seerr-setup" "sonarr-rootfolders" "prowlarr-indexers" "lidarr-qualityprofiles"];
  assert !lib.hasInfix "ExecStartPre=" (localUnit "jellyfin").text;
  assert local.services.qbittorrent.configFile == null && local.services.qbittorrent.serverConfig == {};
  assert !local.nixflix.downloadarr.enable && local.nixflix.torrentClients.qbittorrent.categories.music == "/srv/media/downloads/torrent/music";
  assert lib.all matching (builtins.attrNames cats);
  assert (map (root: root.path) nixflix.lidarr.config.rootFolders) == ["/mnt/media/music"];
  assert nixflix.jellyfin.libraries.Music.paths == ["/mnt/media/music"];
  assert nixflix.seerr.jellyfin.libraryFilter.names == ["Movies" "Shows"];
  assert lib.elem managed.sanctum.media.recyclarr.profileName managed.sanctum.media.preferences.videoProfiles;
  assert nixflix.seerr.radarr.Radarr.activeDirectory == "/mnt/media/movies";
  assert nixflix.seerr.sonarr.Sonarr.activeDirectory == "/mnt/media/tv";
  assert nixflix.lidarr.dataDir == "/var/lib/test-media/lidarr" && managed.services.bazarr.dataDir == "/var/lib/test-media/bazarr";
  assert managed.services.qbittorrent.profileDir == "/var/lib/test-media/qbittorrent";
  assert managed.services.qbittorrent.serverConfig == {} && managed.services.qbittorrent.configFile == template.path;
  assert template.owner == "qbittorrent" && template.mode == "0400";
  assert lib.hasInfix managed.sops.placeholder."media/qbittorrent/pbkdf2" template.content;
  assert !lib.hasInfix managed.sops.placeholder."media/qbittorrent/password" template.content;
  assert lib.hasInfix "Session\\TempPath=/mnt/media/downloads/torrent/temp" template.content;
  assert lib.all (n: !lib.hasInfix "/srv/qbittorrent" managed.systemd.units."${n}.service".text) daemons; true
