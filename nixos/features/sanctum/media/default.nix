{
  inputs,
  self,
  ...
}: {
  flake.nixosModules.sanctum-media = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (lib) mkOption types;
    cfg = config.sanctum.media;
    defaults = (import (inputs.nixflix.outPath + "/modules/globals.nix") {inherit lib;}).config.nixflix.globals;
    secret = name: {
      _secret =
        if cfg.configureApplications
        then config.sops.secrets."media/${name}".path
        else "/run/secrets/media/${name}";
    };
    arr = name: {
      enable = true;
      openFirewall = false;
      settings.server.bindAddress = "127.0.0.1";
      config =
        {
          apiKey = secret "${name}/api";
          hostConfig = {
            username = secret "${name}/username";
            password = secret "${name}/password";
            authenticationMethod = "forms";
            authenticationRequired = "enabled";
          };
        }
        // lib.optionalAttrs (name != "prowlarr") {
          mediaManagement = {
            copyUsingHardlinks = true;
            setPermissionsLinux = false;
          };
        };
    };
    bazarrPeer = name: {
      ip = config.nixflix.${name}.connectionAddress;
      inherit (config.nixflix.${name}.config.hostConfig) port;
      ssl = false;
      base_url = "";
      apikey = secret "${name}/api";
    };
    jf = "${cfg.stateDir}/jellyfin";
    index = "${pkgs.jellyfin-web}/share/jellyfin-web/index.html";
    patchedIndex = pkgs.runCommand "jellyfin-index.html" {} ''
      sed "s#</head>#<script src=\"configurationpage?name=skip-intro-button.js\"></script></head>#" ${index} > $out
      grep -q 'skip-intro-button.js' $out
    '';
    directory = default:
      mkOption {
        inherit default;
        type = types.strMatching "/[A-Za-z0-9_-]+(/[A-Za-z0-9_-]+)*";
      };
    identities = mkOption {
      type = types.attrsOf types.ints.positive;
      default = {};
    };
  in {
    imports = [
      self.nixosModules.sanctum-core
      inputs.nixflix.nixosModules.default
      inputs.sops-nix.nixosModules.sops
      ./_registry.nix
      ./_storage.nix
      ./_configure.nix
      ./_backup.nix
      ./_beets.nix
      ./_report.nix
      (import ./_trackfs.nix {inherit self;})
    ];
    options.sanctum.media = {
      enable = lib.mkEnableOption "Nixflix with the Sanctum media registry";
      configureApplications = mkOption {
        type = types.bool;
        default = true;
        description = "Configure applications through Nixflix and SOPS. Disable for application-owned accounts and settings.";
      };
      mediaDir = directory "/srv/media";
      stateDir = directory "/var/lib/sanctum-media";
      requiredPaths = mkOption {
        type = types.listOf types.path;
        default = [];
        description = "Files that must exist for the media services to start.";
      };
      inaccessiblePaths = mkOption {
        type = types.listOf types.path;
        default = [];
        description = "Additional directories hidden from the media daemons.";
      };
      jellyfinAlias = mkOption {
        type = types.nullOr types.path;
        default = null;
        description = "Additional mount point for Jellyfin state referenced by stored metadata.";
      };
      uids = identities;
      gids = identities;
      jellyfinAdmin = mkOption {type = types.nonEmptyStr;};
      resumeStorage = mkOption {
        type = types.enum ["Legacy" "SQLite"];
        default = "Legacy";
        description = "qBittorrent resume format. Match the client profile when reusing it.";
      };
    };
    config = lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = lib.all (name: !config.services.${name}.enable) ["jellyfin" "seerr" "sonarr" "radarr" "lidarr" "prowlarr"];
          message = "Nixflix must be the sole owner of its media daemons.";
        }
        {
          assertion = !config.nixflix.nginx.enable && !config.nixflix.caddy.enable;
          message = "Use Sanctum for media proxying.";
        }
      ];
      sops = lib.mkIf cfg.configureApplications {
        secrets =
          lib.genAttrs (map (s: "media/${s}") (
            lib.concatMap (n: ["${n}/api" "${n}/username" "${n}/password"]) ["sonarr" "radarr" "lidarr" "prowlarr"]
            ++ ["qbittorrent/username" "qbittorrent/password" "qbittorrent/pbkdf2" "jellyfin/api" "jellyfin/password" "seerr/api"]
          )) (_: {
            owner = "root";
            mode = "0400";
          });
        templates."seerr.env" = {
          mode = "0400";
          owner = "root";
          content = "API_KEY=${config.sops.placeholder."media/seerr/api"}\n";
          restartUnits = ["seerr.service"];
        };
      };
      nixflix = {
        enable = true;
        inherit (cfg) stateDir mediaDir;
        globals = lib.mkForce (lib.recursiveUpdate defaults {inherit (cfg) uids gids;});
        notif.enable = false;
        recyclarr.enable = false;
        postgres.enable = false;
        sonarr = arr "sonarr";
        radarr = arr "radarr";
        lidarr = arr "lidarr";
        prowlarr = arr "prowlarr";
        jellyfin = {
          enable = true;
          openFirewall = false;
          dataDir = "${jf}/data";
          configDir = "${jf}/config";
          cacheDir = "${jf}/cache";
          logDir = "${jf}/log";
          system.metadataPath = "${jf}/data/metadata";
          network = {
            localNetworkAddresses = ["127.0.0.1"];
            knownProxies = ["127.0.0.1"];
          };
          apiKey = secret "jellyfin/api";
          users.${cfg.jellyfinAdmin} = {
            mutable = true;
            policy.isAdministrator = true;
            password = secret "jellyfin/password";
          };
        };
        seerr = {
          enable = true;
          openFirewall = false;
          apiKey = secret "seerr/api";
          jellyfin = {
            enableAllLibraries = false;
            libraryFilter.names = ["Movies" "Shows"];
          };
        };
      };
      systemd.services.jellyfin.serviceConfig.BindReadOnlyPaths = ["${patchedIndex}:${index}"];
      services.bazarr = {
        enable = true;
        user = "bazarr";
        group = "media";
        dataDir = "${cfg.stateDir}/bazarr";
        settings = lib.mkIf cfg.configureApplications {
          general = {
            use_sonarr = true;
            use_radarr = true;
          };
          sonarr = bazarrPeer "sonarr";
          radarr = bazarrPeer "radarr";
        };
      };
      users.groups.media = {};
      users.users.bazarr.uid = config.nixflix.globals.uids.bazarr;
      users.users.qbittorrent = lib.mkForce {uid = config.nixflix.globals.uids.qbittorrent;};
      boot.kernel.sysctl."fs.protected_hardlinks" = 1;
    };
  };
}
