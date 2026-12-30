{
  inputs,
  self,
  ...
}: {
  imports = [./browsec.nix];
  flake.nixosModules.sanctum-media = {
    config,
    lib,
    ...
  }: let
    inherit (lib) mkOption types;
    cfg = config.sanctum.media;
    defaults = (import (inputs.nixflix.outPath + "/modules/globals.nix") {inherit lib;}).config.nixflix.globals;
    checkIds = field: accounts: let
      attr = "${field}s";
    in
      lib.mapAttrsToList (name: id: {
        assertion = defaults.${attr} ? ${name} && (accounts.${name}.${field} or null) == id;
        message = "sanctum.media.${attr}.${name}: expected an enabled Nixflix account with ${field} ${toString id}.";
      })
      cfg.${attr};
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
    layout = import ./layout.nix {inherit config lib;};
    jf = layout.state.jellyfin;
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
      ./registry.nix
      ./storage.nix
      ./bypass.nix
      ./configure.nix
      ./arr-tools.nix
      ./backup.nix
      ./beets.nix
      ./report.nix
      ./indexers.nix
      ./preferences.nix
      (import ./yandex-music.nix {inherit self;})
      (import ./music-fetch.nix {inherit self;})
      (import ./trackfs.nix {inherit self;})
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
      sanctum.tcpPorts = {
        flaresolverr = lib.optional config.services.flaresolverr.enable config.services.flaresolverr.port;
        "qbittorrent.peer" = lib.optional (config.services.qbittorrent.torrentingPort != null) config.services.qbittorrent.torrentingPort;
      };
      assertions =
        map (name: let
          app = config.nixflix.${name};
          server = app.settings.server;
          host = app.config.hostConfig;
        in {
          assertion =
            app.dataDir
            == layout.state.${name}
            && host.port == server.port
            && server.urlBase == ""
            && host.urlBase == ""
            && server.bindAddress == "127.0.0.1"
            && app.connectionAddress == "127.0.0.1";
          message = "sanctum.media: ${name} must use its state directory and a loopback listener without a path prefix. Set nixflix.${name}.config.hostConfig.port to change its port.";
        })
        layout.arr
        ++ map (name: {
          assertion = config.systemd.services.${name}.serviceConfig.User == name;
          message = "sanctum.media: ${name} must run as its own account for directory ownership and routing.";
        })
        layout.daemons
        ++ checkIds "uid" config.users.users
        ++ checkIds "gid" config.users.groups
        ++ [
          {
            assertion =
              config.nixflix.seerr.dataDir
              == layout.state.seerr
              && config.services.bazarr.dataDir == layout.state.bazarr
              && config.services.qbittorrent.profileDir == layout.state.qbittorrent
              && config.services.qbittorrent.webuiPort == layout.ports.qbittorrent
              && config.nixflix.jellyfin.configDir == "${jf}/config"
              && config.nixflix.jellyfin.dataDir == "${jf}/data"
              && config.nixflix.jellyfin.cacheDir == "${jf}/cache"
              && config.nixflix.jellyfin.network.baseUrl == "";
            message = "sanctum.media: set stateDir for all application data, use the Nixflix qBittorrent webuiPort and serve Jellyfin at the domain root.";
          }
          {
            assertion = lib.all (name: !config.services.${name}.enable) (layout.arr ++ ["jellyfin" "seerr"]);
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
            lib.concatMap (n: ["${n}/api" "${n}/username" "${n}/password"]) layout.arr
            ++ ["qbittorrent/username" "qbittorrent/password" "qbittorrent/pbkdf2" "jellyfin/api" "jellyfin/password" "seerr/api"]
          )) (_: {
            owner = "root";
            mode = "0400";
          });
        templates =
          lib.listToAttrs (map (app:
            lib.nameValuePair "media-${app}.xml" {
              mode = "0400";
              owner = "root";
              content = "<Config><ApiKey>${config.sops.placeholder."media/${app}/api"}</ApiKey></Config>";
            })
          layout.arr)
          // {
            "seerr.env" = {
              mode = "0400";
              owner = "root";
              content = "API_KEY=${config.sops.placeholder."media/seerr/api"}\n";
              restartUnits = ["seerr.service"];
            };
          };
      };
      nixflix =
        lib.genAttrs layout.arr arr
        // {
          enable = true;
          inherit (cfg) stateDir mediaDir;
          globals = lib.mkForce (lib.recursiveUpdate defaults {inherit (cfg) uids gids;});
          notif.enable = false;
          recyclarr.enable = false;
          postgres.enable = false;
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
              libraryFilter.names = lib.mkDefault layout.videoLibraries;
            };
          };
        };
      services.bazarr = {
        enable = true;
        user = "bazarr";
        group = "media";
        dataDir = layout.state.bazarr;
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
