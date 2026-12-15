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
  adopt = evaluate {sanctum.media.mode = "adopt";};
  managed = evaluate {
    sanctum = {
      media = {
        mode = "managed";
        legacyDownloads = false;
        mediaDir = "/mnt/media";
        stateDir = "/var/lib/test-media";
        approved = ["lidarr-config" "lidarr-mediamanagement" "lidarr-downloadclients"];
      };
      jellyfin.port = 18096;
      jellyseerr.port = 15055;
      qbittorrent.port = 18888;
    };
  };
  bad = evaluate {
    sanctum.media = {
      mode = "managed";
      stateDir = "/srv/media/private";
      restoredCredentials = true;
      approved = ["sonarr-downloadclients" "prowlarr-indexers" "lidarr-config" "lidarr-rootfolders"];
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
  adoptionUnit = name: adopt.systemd.units."${name}.service";
  disabled = name: let unit = adoptionUnit name; in !unit.enable && unit.wantedBy == [] && unit.requiredBy == [];
  guarded = name: let
    unit = (adoptionUnit name).text;
  in
    lib.all (line: lib.hasInfix "\n${line}\n" unit) [
      "AssertPathIsMountPoint=/srv/media"
      "AssertPathIsMountPoint=/srv/qbittorrent"
      "AssertPathExists=/var/lib/sanctum-media/.restore-verified"
    ];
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
  assert builtins.all (c: builtins.all (check: check.assertion) c.assertions) [adopt managed];
  assert rejected "separate the media";
  assert rejected "Restored credentials require managed mode";
  assert rejected "empty indexer list";
  assert rejected "requires blocked services";
  assert rejected "review both Lidarr profiles";
  assert enabled adopt == services && enabled managed == services;
  assert lib.all (name: dashboard.${name}.href == "https://${name}.example.org") services;
  assert lib.all (name: proxy name == "http://127.0.0.1:${toString (port name)}" && !(builtins.elem (port name) managed.networking.firewall.allowedTCPPorts)) services;
  assert nixflix.jellyfin.network.internalHttpPort == 18096 && port "jellyfin" == 18096;
  assert nixflix.seerr.port == 15055 && port "jellyseerr" == 15055;
  assert managed.services.qbittorrent.webuiPort == 18888 && port "qbittorrent" == 18888;
  assert lib.all (n: managed.users.users.${n}.uid == ids.${n}) (builtins.attrNames ids);
  assert managed.users.groups.media.gid == 987;
  assert lib.all guarded (daemons ++ ["nixflix-setup-dirs"]);
  assert lib.all disabled ["jellyfin-api-key" "jellyfin-libraries" "seerr-setup" "sonarr-rootfolders" "prowlarr-indexers" "lidarr-qualityprofiles"];
  assert lib.all (n: !lib.hasInfix "ExecStartPre=" (adoptionUnit n).text) ["jellyfin" "qbittorrent"];
  assert adopt.services.qbittorrent.configFile == null && adopt.services.qbittorrent.serverConfig == {};
  assert !adopt.nixflix.downloadarr.enable && adopt.nixflix.torrentClients.qbittorrent.categories == {};
  assert lib.all matching (builtins.attrNames cats);
  assert (map (root: root.path) nixflix.lidarr.config.rootFolders) == ["/mnt/media/music"];
  assert nixflix.jellyfin.libraries.Music.paths == ["/mnt/media/music"];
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
