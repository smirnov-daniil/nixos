{
  config,
  options,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) genAttrs mkForce mkIf mkMerge optional optionals;
  cfg = config.sanctum.media;
  inherit (cfg) configureApplications mediaDir stateDir jellyfinAlias;
  layout = import ./_layout.nix {inherit config lib;};
  inherit (layout) libraries arr daemons roots state setup;
  writable =
    genAttrs libraries (_: [mediaDir])
    // {
      qbittorrent = [layout.torrent];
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
      BindPaths = mkIf alias ["${state.jellyfin}:${jellyfinAlias}"];
      ReadWritePaths = mkIf (name != "seerr") (
        [state.${name}] ++ optional alias jellyfinAlias ++ (writable.${name} or [])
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
  useBuiltins = options.nixflix.lidarr.config.metadataProfiles.highestPrio == (lib.mkOptionDefault []).priority;
  unused =
    optional (config.nixflix.prowlarr.config.indexers == []) "prowlarr-indexers"
    ++ optional useBuiltins "lidarr-metadataprofiles";
  allowed =
    if configureApplications
    then lib.subtractLists unused (arrUnits ++ setupUnits)
    else [];
  blocked = lib.subtractLists allowed (arrUnits ++ setupUnits) ++ ["prowlarr-indexer-proxies" "seerr-env"];
  services = config.systemd.services;
  enabled = builtins.attrNames (lib.filterAttrs (n: unit: lib.any (d: lib.hasPrefix "${d}-" n) daemons && unit.enable) services);
  deps = lib.concatMap (n: services.${n}.requires ++ services.${n}.wants) (daemons ++ allowed);
  missing = lib.intersectLists deps (map (name: "${name}.service") blocked);
  seerrDeps = [setup] ++ optionals configureApplications ["jellyfin-setup-wizard.service" "jellyfin-plugins.service"];
  guard.unitConfig = {
    ConditionPathExists = cfg.requiredPaths;
    RequiresMountsFor = [mediaDir stateDir];
    AssertPathIsMountPoint = [cfg.mediaDir];
    AssertPathExists = mkIf configureApplications "!${layout.webui}";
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
          ExecStartPost = mkForce "${pkgs.curl}/bin/curl -fs --retry 90 --retry-connrefused --retry-delay 1 --max-time 3 -o /dev/null ${layout.url name}/ping";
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
          builtins.attrValues layout.databases
          ++ map layout.xml arr
          ++ [layout.jellyfinSystem layout.seerrSettings layout.bazarrSettings layout.webui]
        );
        sonarr-config.script = mkIf configureApplications (lib.mkBefore (let
          inherit (config.nixflix.sonarr.config) apiKey;
        in ''
          until ${pkgs.curl}/bin/curl -fs --max-time 3 --variable key@${lib.escapeShellArg apiKey._secret} \
            --expand-header 'X-Api-Key: {{key:trim}}' \
            ${lib.escapeShellArg "${layout.api.sonarr}/config/host"} \
            | ${pkgs.jq}/bin/jq -e '(.username // "") != ""' >/dev/null; do
            if (( SECONDS >= 90 )); then echo 'Sonarr did not initialize its first user' >&2; exit 1; fi
            sleep 1
          done
        ''));
        seerr-setup.preStart = mkIf configureApplications ''
          ${pkgs.curl}/bin/curl -fs --retry 120 --retry-connrefused --retry-delay 1 --max-time 3 -o /dev/null ${layout.url "seerr"}/api/v1/status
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
            InaccessiblePaths = ["-${layout.downloads}" "-${cfg.mediaDir}/torrent"];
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
