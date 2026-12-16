{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) genAttrs mkForce mkIf mkMerge optional optionals;
  cfg = config.sanctum.media;
  fresh = cfg.mode == "fresh";
  adopt = cfg.mode == "adopt";
  libraries = ["sonarr" "radarr" "lidarr"];
  arr = libraries ++ ["prowlarr"];
  daemons = arr ++ ["jellyfin" "seerr" "bazarr" "qbittorrent"];
  arrUnits =
    map (name: "${name}-config") arr
    ++ optionals (!adopt) (map (name: "${name}-downloadclients") arr)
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
    if fresh
    then lib.subtractLists (optional noIndexers "prowlarr-indexers") (arrUnits ++ setupUnits)
    else cfg.approved;
  blocked = lib.subtractLists allowed (arrUnits ++ setupUnits) ++ ["prowlarr-indexer-proxies" "seerr-env"];
  services = config.systemd.services;
  enabled = builtins.attrNames (lib.filterAttrs (n: unit: lib.any (d: lib.hasPrefix "${d}-" n) daemons && unit.enable) services);
  deps = lib.concatMap (n: services.${n}.requires ++ services.${n}.wants) (daemons ++ allowed);
  missing = lib.intersectLists deps (map (name: "${name}.service") blocked);
  setup = "nixflix-setup-dirs.service";
  seerrDeps = [setup] ++ optionals fresh ["jellyfin-setup-wizard.service" "jellyfin-plugins.service"];
  extra = optional cfg.legacyDownloads "/srv/qbittorrent";
  guard.unitConfig = {
    RequiresMountsFor = [cfg.mediaDir cfg.stateDir] ++ extra;
    AssertPathIsMountPoint = [cfg.mediaDir] ++ extra;
    AssertPathExists =
      if fresh
      then ["${cfg.stateDir}/.fresh-approved" "!${cfg.stateDir}/.restore-verified"]
      else ["${cfg.stateDir}/.restore-verified" "!${cfg.stateDir}/.fresh-approved"] ++ optional (!adopt) "${cfg.stateDir}/.download-policy-verified";
  };
in {
  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = (!fresh || !cfg.legacyDownloads) && (!adopt || cfg.legacyDownloads);
        message = "sanctum.media: adopt requires the legacy download mount and fresh forbids it.";
      }
      {
        assertion = (cfg.mode == "managed" || cfg.approved == []) && lib.all (name: builtins.elem name arrUnits) cfg.approved;
        message = "sanctum.media.approved accepts only reviewed Arr units in managed mode.";
      }
      {
        assertion = !(builtins.elem "prowlarr-indexers" allowed && noIndexers);
        message = "sanctum.media: refusing to reconcile an empty indexer list.";
      }
      {
        assertion = builtins.elem "lidarr-rootfolders" allowed -> lib.all (name: builtins.elem name allowed) ["lidarr-qualityprofiles" "lidarr-metadataprofiles"];
        message = "sanctum.media: review both Lidarr profiles before managing its root folders.";
      }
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
      (mkIf cfg.restoredCredentials (genAttrs arr (name: let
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
        nixflix-setup-dirs.unitConfig.AssertFileNotEmpty = mkIf (!fresh) (
          map (name: "${cfg.stateDir}/${name}/${name}.db") arr
          ++ ["${cfg.stateDir}/jellyfin/data/data/jellyfin.db" "${cfg.stateDir}/seerr/settings.json"]
        );
        sonarr-config.script = mkIf fresh (lib.mkBefore (let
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
        seerr-setup.preStart = mkIf fresh ''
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
            ExecStartPre = mkIf (!fresh) (mkForce []);
            UMask = "0077";
            ReadOnlyPaths = [cfg.mediaDir];
            InaccessiblePaths = ["-${cfg.mediaDir}/downloads" "-${cfg.mediaDir}/torrent"] ++ map (p: "-${p}") extra;
          };
        };
        seerr = {
          requires = mkForce seerrDeps;
          after = mkForce (["network-online.target" "jellyfin.service"] ++ seerrDeps);
          serviceConfig.EnvironmentFile = mkForce (
            if cfg.restoredCredentials
            then []
            else config.sops.templates."seerr.env".path
          );
        };
      }
    ];
  };
}
