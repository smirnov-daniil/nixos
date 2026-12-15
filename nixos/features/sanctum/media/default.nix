{
  inputs,
  self,
  ...
}: let
  leaves = ["bazarr" "jellyfin" "jellyseerr" "lidarr" "prowlarr" "qbittorrent" "radarr" "sonarr"];
in {
  flake.nixosModules.sanctum-media = {
    config,
    lib,
    ...
  }: let
    inherit (lib) mkOption types;
    cfg = config.sanctum.media;
    defaults = (import (inputs.nixflix.outPath + "/modules/globals.nix") {inherit lib;}).config.nixflix.globals;
    secret = name: {
      _secret =
        if cfg.restoredCredentials
        then "/run/secrets/media/${name}"
        else config.sops.secrets."media/${name}".path;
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
    imports =
      [
        inputs.nixflix.nixosModules.default
        inputs.sops-nix.nixosModules.sops
        ./_storage.nix
        ./_configure.nix
      ]
      ++ map (name: self.nixosModules."sanctum-${name}") leaves;
    options.sanctum.media = {
      enable = lib.mkEnableOption "Nixflix with the Sanctum media registry";
      mode = mkOption {
        type = types.enum ["fresh" "adopt" "managed"];
        description = "Explicitly initialize an empty installation, adopt restored data, or apply reviewed settings.";
      };
      mediaDir = directory "/srv/media";
      stateDir = directory "/var/lib/sanctum-media";
      legacyDownloads = mkOption {
        type = types.bool;
        default = cfg.mode != "fresh";
        defaultText = lib.literalExpression ''config.sanctum.media.mode != "fresh"'';
        description = "Require the old /srv/qbittorrent mount until every torrent has been accounted for.";
      };
      uids = identities;
      gids = identities;
      jellyfinAdmin = mkOption {type = types.nonEmptyStr;};
      resumeStorage = mkOption {
        type = types.enum ["Legacy" "SQLite"];
        description = "Existing qBittorrent resume format. Never switch implicitly at cutover.";
      };
      restoredCredentials = lib.mkEnableOption "existing application credentials and a private qBittorrent WebUI credential instead of API provisioning";
      approved = mkOption {
        type = types.listOf types.str;
        default = [];
        description = "Reviewed Arr reconciliation units without the .service suffix, only in managed mode.";
      };
    };
    config = lib.mkIf cfg.enable {
      sanctum = lib.genAttrs leaves (_: {enable = true;});
      assertions = [
        {
          assertion = lib.all (name: config.sanctum.${name}.enable) leaves;
          message = "sanctum.media requires all eight Sanctum media entries.";
        }
        {
          assertion = lib.all (name: !config.services.${name}.enable) ["jellyfin" "seerr" "sonarr" "radarr" "lidarr" "prowlarr"];
          message = "Nixflix must be the sole owner of its media daemons.";
        }
        {
          assertion = cfg.restoredCredentials -> cfg.mode == "managed" && cfg.approved == [];
          message = "Restored credentials require managed mode with all API configurators disabled.";
        }
        {
          assertion = !config.nixflix.nginx.enable && !config.nixflix.caddy.enable;
          message = "Use Sanctum for media proxying.";
        }
      ];
      sops = lib.mkIf (!cfg.restoredCredentials) {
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
            internalHttpPort = config.sanctum.jellyfin.port;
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
          inherit (config.sanctum.jellyseerr) port;
          apiKey = secret "seerr/api";
          jellyfin = {
            enableAllLibraries = false;
            libraryFilter.names = ["Movies" "Shows"];
          };
        };
      };
      services.bazarr.settings = lib.mkIf (cfg.mode != "adopt" && !cfg.restoredCredentials) {
        general = {
          use_sonarr = true;
          use_radarr = true;
        };
        sonarr = bazarrPeer "sonarr";
        radarr = bazarrPeer "radarr";
      };
      users.users.bazarr.uid = config.nixflix.globals.uids.bazarr;
      users.users.qbittorrent = lib.mkForce {uid = config.nixflix.globals.uids.qbittorrent;};
      boot.kernel.sysctl."fs.protected_hardlinks" = 1;
    };
  };
}
