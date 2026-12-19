{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) genAttrs mkForce mkIf mkMerge optional optionals;
  cfg = config.sanctum.media;
  inherit (cfg) configureApplications mediaDir stateDir jellyfinAlias;
  libraries = ["sonarr" "radarr" "lidarr"];
  arr = libraries ++ ["prowlarr"];
  daemons = arr ++ ["jellyfin" "seerr" "bazarr" "qbittorrent"];
  roots = genAttrs libraries (name: lib.head config.nixflix.${name}.mediaDirs);
  writable =
    genAttrs libraries (_: [mediaDir])
    // {
      qbittorrent = [config.nixflix.torrentClients.qbittorrent.downloadsDir];
      bazarr = [roots.sonarr roots.radarr];
    };
  isolation = name: let
    alias = name == "jellyfin" && jellyfinAlias != null;
    hidden =
      if alias
      then lib.remove jellyfinAlias cfg.inaccessiblePaths
      else cfg.inaccessiblePaths;
  in {
    serviceConfig = {
      InaccessiblePaths = map (path: "-${path}") hidden;
      ProtectSystem = mkForce "strict";
      PrivateTmp = mkForce "disconnected";
      BindPaths = mkIf alias ["${stateDir}/jellyfin:${jellyfinAlias}"];
      ReadWritePaths = mkIf (name != "seerr") (
        ["${stateDir}/${name}"] ++ optional alias jellyfinAlias ++ (writable.${name} or [])
      );
      ReadOnlyPaths = mkIf (name != "jellyfin") (
        if roots ? ${name}
        then lib.remove roots.${name} (lib.attrValues roots)
        else [mediaDir]
      );
    };
  };
  arrUnits =
    map (name: "${name}-config") arr
    ++ map (name: "${name}-downloadclients") arr
    ++ lib.concatMap (name: map (suffix: "${name}-${suffix}") ["rootfolders" "delayprofiles" "metadata" "mediamanagement"]) libraries
    ++ [
      "lidarr-naming"
      "lidarr-qualityprofiles"
      "lidarr-metadataprofiles"
      "lidarr-metadataprovider"
      "prowlarr-tags"
      "prowlarr-indexers"
      "prowlarr-applications"
    ];
  setupUnits = [
    "jellyfin-api-key"
    "jellyfin-setup-wizard"
    "jellyfin-plugins"
    "jellyfin-system-config"
    "jellyfin-users-config"
    "jellyfin-libraries"
    "jellyfin-livetv"
    "jellyfin-branding-config"
    "jellyfin-metadata-config"
    "seerr-setup"
    "seerr-jellyfin"
    "seerr-libraries"
    "seerr-radarr"
    "seerr-sonarr"
    "seerr-user-settings"
  ];
  noIndexers = config.nixflix.prowlarr.config.indexers == [];
  allowed =
    if configureApplications
    then lib.subtractLists (optional noIndexers "prowlarr-indexers") (arrUnits ++ setupUnits)
    else [];
  blocked = lib.subtractLists allowed (arrUnits ++ setupUnits) ++ ["prowlarr-indexer-proxies" "seerr-env"];
  services = config.systemd.services;
  enabled = builtins.attrNames (lib.filterAttrs (n: unit: lib.any (d: lib.hasPrefix "${d}-" n) daemons && unit.enable) services);
  deps = lib.concatMap (n: services.${n}.requires ++ services.${n}.wants) (daemons ++ allowed);
  missing = lib.intersectLists deps (map (name: "${name}.service") blocked);
  setup = "nixflix-setup-dirs.service";
  seerrDeps = [setup] ++ optionals configureApplications ["jellyfin-setup-wizard.service" "jellyfin-plugins.service"];
  guard.unitConfig = {
    ConditionPathExists = cfg.requiredPaths;
    RequiresMountsFor = [cfg.mediaDir cfg.stateDir];
    AssertPathIsMountPoint = [cfg.mediaDir];
    AssertPathExists = mkIf configureApplications "!${cfg.stateDir}/.qbittorrent-webui";
  };
in {
  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = enabled == lib.sort builtins.lessThan allowed;
        message = "sanctum.media: unexpected set of API configuration services: ${lib.concatStringsSep ", " enabled}";
      }
      {
        assertion = missing == [];
        message = "sanctum.media: configuration requires blocked services: ${lib.concatStringsSep ", " missing}";
      }
    ];
    systemd.services = mkMerge [
      (genAttrs (daemons ++ allowed ++ ["nixflix-setup-dirs"]) (_: guard))
      (mkIf (!configureApplications) (genAttrs daemons isolation))
      (mkIf (!configureApplications) (genAttrs arr (name: let
        app = config.nixflix.${name};
      in {
        serviceConfig = {
          LoadCredential = mkForce [];
          ExecStart = mkForce "${lib.getExe app.package} -nobrowser -data='${app.dataDir}'";
          ExecStartPost = mkForce "${pkgs.curl}/bin/curl -fs --retry 90 --retry-connrefused --retry-delay 1 --max-time 3 -o /dev/null http://127.0.0.1:${toString app.config.hostConfig.port}/ping";
        };
      })))
      (genAttrs blocked (_: {
        enable = mkForce false;
        wantedBy = mkForce [];
        requiredBy = mkForce [];
      }))
      (genAttrs allowed (_: {
        after = [setup];
        requires = [setup];
        serviceConfig.UMask = "0077";
      }))
      {
        nixflix-setup-dirs.unitConfig.AssertFileNotEmpty = mkIf (!configureApplications) (
          map (name: "${cfg.stateDir}/${name}/${name}.db") arr
          ++ map (path: "${stateDir}/${path}") [
            "jellyfin/data/data/jellyfin.db"
            "seerr/settings.json"
            "sonarr/config.xml"
            "radarr/config.xml"
            "lidarr/config.xml"
            "prowlarr/config.xml"
            "jellyfin/config/system.xml"
            "seerr/db/db.sqlite3"
            "bazarr/db/bazarr.db"
            "bazarr/config/config.yaml"
            ".qbittorrent-webui"
          ]
        );
        sonarr-config.script = mkIf configureApplications (lib.mkBefore (let
          inherit (config.nixflix.sonarr.config) hostConfig apiVersion apiKey;
        in ''
          until ${pkgs.curl}/bin/curl -fs --max-time 3 --variable key@${lib.escapeShellArg apiKey._secret} \
            --expand-header 'X-Api-Key: {{key:trim}}' \
            'http://127.0.0.1:${toString hostConfig.port}${hostConfig.urlBase}/api/${apiVersion}/config/host' \
            | ${pkgs.jq}/bin/jq -e '(.username // "") != ""' >/dev/null; do
            if (( SECONDS >= 90 )); then echo 'Sonarr did not initialize its first user' >&2; exit 1; fi
            sleep 1
          done
        ''));
        seerr-setup.preStart = mkIf configureApplications ''
          ${pkgs.curl}/bin/curl -fs --retry 120 --retry-connrefused --retry-delay 1 --max-time 3 -o /dev/null http://127.0.0.1:${toString config.nixflix.seerr.port}/api/v1/status
        '';
        bazarr = {
          after = [setup];
          requires = [setup];
          serviceConfig.UMask = "0002";
        };
        jellyfin = {
          requires = [setup];
          serviceConfig = {
            ExecStartPre = mkIf (!configureApplications) (mkForce []);
            UMask = "0077";
            ReadOnlyPaths = [cfg.mediaDir];
            InaccessiblePaths = ["-${cfg.mediaDir}/downloads" "-${cfg.mediaDir}/torrent"];
          };
        };
        seerr = {
          requires = mkForce seerrDeps;
          after = mkForce (["network-online.target" "jellyfin.service"] ++ seerrDeps);
          serviceConfig.EnvironmentFile = mkForce (
            if configureApplications
            then config.sops.templates."seerr.env".path
            else []
          );
        };
      }
    ];
  };
}
