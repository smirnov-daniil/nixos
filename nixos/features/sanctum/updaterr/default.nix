import ../_service.nix "updaterr" ({
  cfg,
  config,
  sanctum,
  lib,
  pkgs,
  self,
  ...
}: let
  integrated = sanctum.media.enable or false;
  inherit (config) nixflix;
  apps = ["radarr" "sonarr"];
  units = map (app: "${app}.service") apps;
  peer = app: port: {
    port = lib.mkOption {
      type = lib.types.port;
      default =
        if integrated
        then nixflix.${app}.config.hostConfig.port
        else port;
    };
    dataDir = lib.mkOption {
      type = lib.types.str;
      default =
        if integrated
        then nixflix.${app}.dataDir
        else "/var/lib/${app}";
    };
  };
in {
  options = {
    port = lib.mkOption {
      type = lib.types.port;
      default = 5290;
    };
    mediaDir = lib.mkOption {
      type = lib.types.str;
      default =
        if integrated
        then sanctum.media.mediaDir
        else "/srv/media";
    };
    radarr = peer "radarr" 7878;
    sonarr = peer "sonarr" 8989;
    qbitPort = lib.mkOption {
      type = lib.types.port;
      default =
        if integrated
        then nixflix.torrentClients.qbittorrent.webuiPort
        else 8888;
    };
    autoDownload = lib.mkEnableOption "automatic downloads for missing Russian audio";
    minSeeders = lib.mkOption {
      type = lib.types.ints.positive;
      default = 3;
    };
    maxMovieGiB = lib.mkOption {
      type = lib.types.ints.positive;
      default = 20;
    };
    maxEpisodeGiB = lib.mkOption {
      type = lib.types.ints.positive;
      default = 5;
    };
    encryptedLogin = lib.mkOption {
      type = lib.types.str;
      default = "/etc/credstore.encrypted/updaterr-qbit";
    };
  };

  registry = {
    inherit (cfg) port;
    description = "Updaterr";
    allowedNetworks = lib.mkDefault ["100.64.0.0/10"];
    homepage = {
      enable = true;
      name = "Updaterr";
      category = "Media";
      icon = "mdi-movie-open-play";
      description = "External Russian audio";
      siteMonitor = "http://127.0.0.1:${toString cfg.port}/api/health";
    };
  };

  config = let
    setup = lib.optional integrated "nixflix-setup-dirs.service";
    stage = "${cfg.mediaDir}/downloads/torrent/updaterr";
    libraries = ["${cfg.mediaDir}/movies" "${cfg.mediaDir}/tv"];
    policy = import ../../../../packages/updaterr/_settings.nix {
      inherit (cfg) autoDownload minSeeders maxMovieGiB maxEpisodeGiB;
    };
    package = self.packages.${pkgs.stdenv.hostPlatform.system}.updaterr;
  in {
    users.groups.media = {};
    users.users.updaterr = {
      isSystemUser = true;
      group = "media";
    };
    systemd.tmpfiles.settings.updaterr = {
      "${stage}".d = {
        user = "updaterr";
        group = "media";
        mode = "2770";
      };
    };
    systemd.services.updaterr = {
      description = "Updaterr automatic external Russian audio";
      wantedBy = ["multi-user.target"];
      requires = setup;
      after = setup ++ units ++ ["qbittorrent.service"];
      wants = units ++ ["qbittorrent.service"];
      unitConfig = {
        RequiresMountsFor = [cfg.mediaDir];
        ConditionPathExists = [cfg.encryptedLogin] ++ lib.optionals integrated sanctum.media.requiredPaths;
      };
      environment =
        {
          PORT = toString cfg.port;
          UPDATERR_POLICY = pkgs.writeText "updaterr-policy.json" (builtins.toJSON policy);
          PRIMARY_LANGUAGE = policy.language;
          SECOND_LANGUAGE = policy.secondLanguage;
          UPDATE_CHECK = "false";
          DATA_DIR = "/var/lib/updaterr";
          STAGING_DIR = stage;
          LIBRARY_ROOTS = builtins.toJSON libraries;
          QBIT_URL = "http://127.0.0.1:${toString cfg.qbitPort}";
        }
        // lib.concatMapAttrs (app: peerCfg: {
          "${lib.toUpper app}_URL" = "http://127.0.0.1:${toString peerCfg.port}";
          "${lib.toUpper app}_CONFIG" = "%d/${app}.xml";
        }) (lib.getAttrs apps cfg);
      serviceConfig = {
        User = "updaterr";
        Group = "media";
        StateDirectory = "updaterr";
        StateDirectoryMode = "0700";
        WorkingDirectory = "/var/lib/updaterr";
        LoadCredential = map (app: "${app}.xml:${cfg.${app}.dataDir}/config.xml") apps;
        LoadCredentialEncrypted = ["updaterr-qbit:${cfg.encryptedLogin}"];
        ExecStart = lib.getExe package;
        Restart = "on-failure";
        RestartSec = 20;
        UMask = "0007";
        PrivateTmp = true;
        PrivateDevices = true;
        ProtectHome = true;
        ProtectSystem = "strict";
        NoNewPrivileges = true;
        ReadWritePaths = [stage] ++ libraries;
        IPAddressDeny = "any";
        IPAddressAllow = "localhost";
        RestrictAddressFamilies = ["AF_UNIX" "AF_INET" "AF_INET6"];
      };
    };
  };
})
