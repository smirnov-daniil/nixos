{self}: {
  config,
  lib,
  pkgs,
  ...
}: let
  media = config.sanctum.media;
  cfg = media.musicFetch;
  layout = import ./_layout.nix {inherit config lib;};
  settings = import ./_music-settings.nix {inherit config lib pkgs;};
  searchLimits = perRun: total: maxMiB: {
    perRun = lib.mkOption {
      type = lib.types.ints.positive;
      default = perRun;
    };
    total = lib.mkOption {
      type = lib.types.ints.positive;
      default = total;
    };
    maxMiB = lib.mkOption {
      type = lib.types.ints.positive;
      default = maxMiB;
    };
  };
  daemons = layout.downloaders;
  albums = lib.elem "tai-albums" daemons;
  songs = lib.elem "tai-soul" daemons;
  cmd = "${self.packages.${pkgs.stdenv.hostPlatform.system}.sanctum-music}/bin/sanctum-fetch";
  base = layout.likes;
  target = layout.yandexTarget;
  owner = media.yandexMusic.user;
  guard = "browsec-guard.service";
  shared = {
    UMask = "0027";
    ProtectSystem = "strict";
    ProtectHome = true;
    PrivateTmp = true;
    NoNewPrivileges = true;
    LimitCORE = 0;
  };
  gated = {
    ConditionPathExists = media.requiredPaths;
    RequiresMountsFor = [base target];
  };
  daemon = name: binary: let
    client = settings.clients.${name};
  in {
    wantedBy = ["multi-user.target"];
    unitConfig = gated;
    inherit (client) environment;
    after = [guard "browsec-tun.service" "network-online.target"];
    bindsTo = [guard];
    wants = ["browsec-tun.service" "network-online.target"];
    serviceConfig =
      shared
      // {
        User = name;
        Group = "media";
        StateDirectory = name;
        StateDirectoryMode = "0700";
        WorkingDirectory = layout.serviceState.${name};
        ExecStart = lib.concatStringsSep " " ([cmd name binary] ++ client.arguments);
        Restart = "on-failure";
        RestartSec = 30;
        ReadWritePaths = [layout.downloaderPaths.${name}];
        InaccessiblePaths = [layout.roots.lidarr layout.downloads];
        IPAddressDeny = lib.unique (layout.privateNetworks ++ ["169.254.0.0/16" "fe80::/10"] ++ lib.concatMap (rule: rule.ipCidr or []) config.services.browsec-headless.tun.routing.direct);
        IPAddressAllow = cfg.allowedNetworks;
        Nice = 10;
      };
  };
in {
  options.sanctum.media.musicFetch = {
    enable = lib.mkEnableOption "limited album and single-track downloads via Browsec";
    albumUid = lib.mkOption {type = lib.types.ints.positive;};
    soulUid = lib.mkOption {type = lib.types.ints.positive;};
    indexers = lib.mkOption {
      type = lib.types.listOf lib.types.nonEmptyStr;
      default = [];
      description = "Enabled Prowlarr indexer names to search for albums, in priority order.";
    };
    allowedNetworks = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      description = "Private IP exceptions needed to reach the local resolver.";
    };
    maxLikesAgeHours = lib.mkOption {
      type = lib.types.ints.positive;
      default = 36;
      description = "Stop new searches after this many hours without a successful likes export.";
    };
    minAlbumTracks = lib.mkOption {
      type = lib.types.ints.between 3 45;
      default = 5;
    };
    search.album = searchLimits 6 36 2048;
    search.song = searchLimits 22 120 150;
    maxAlbums = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 0;
      description = "Maximum queued albums across all runs. Zero disables the private qBittorrent instance.";
    };
    maxTracks = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 0;
      description = "Maximum queued tracks across all runs. Zero disables Soulseek.";
    };
    reserveGiB = lib.mkOption {type = lib.types.ints.positive;};
    qbittorrentPort = lib.mkOption {
      type = lib.types.port;
      default = 8896;
    };
    peerPort = lib.mkOption {
      type = lib.types.port;
      default = 48996;
    };
    soulseekPeerPort = lib.mkOption {
      type = lib.types.port;
      default = 50300;
    };
    soulseekPort = lib.mkOption {
      type = lib.types.port;
      default = 5048;
    };
  };

  config = lib.mkIf (daemons != []) {
    assertions = [
      {
        assertion = media.browsec.enable or false;
        message = "sanctum.media.musicFetch needs sanctum-media-browsec with the VPN enabled.";
      }
      {
        assertion = media.yandexMusic.enable;
        message = "sanctum.media.musicFetch needs an enabled Yandex Music export.";
      }
      {
        assertion = !albums || (cfg.indexers != [] && cfg.indexers == lib.unique cfg.indexers);
        message = "sanctum.media.musicFetch.indexers must list the album indexers once each when maxAlbums is positive.";
      }
      {
        assertion = !albums || !songs || cfg.albumUid != cfg.soulUid;
        message = "sanctum.media.musicFetch requires separate downloader accounts.";
      }
    ];
    sanctum.tcpPorts = {
      "musicFetch.qbittorrent" = lib.mkIf albums [cfg.qbittorrentPort cfg.peerPort];
      "musicFetch.soulseek" = lib.mkIf songs [cfg.soulseekPort cfg.soulseekPeerPort];
    };
    sanctum.generatedCredentials.music-fetch = daemons ++ ["tai-music-fetch"];
    users.users = lib.genAttrs daemons (name: {
      uid =
        if name == "tai-albums"
        then cfg.albumUid
        else cfg.soulUid;
      isSystemUser = true;
      group = "media";
    });
    systemd.tmpfiles.rules =
      [
        "d ${base} 0750 root media -"
        "d ${target} 2750 ${owner} media -"
      ]
      ++ map (name: "d ${layout.downloaderPaths.${name}} 2750 ${name} media -") daemons;
    systemd.services = {
      tai-albums = lib.mkIf albums (daemon "tai-albums" "${pkgs.qbittorrent-nox}/bin/qbittorrent-nox");
      tai-soul = lib.mkIf songs (daemon "tai-soul" "${pkgs.slskd}/bin/slskd");
      tai-music-fetch = {
        unitConfig = gated;
        environment.MUSIC_FETCH_CONFIG = pkgs.writeText "music-fetch.json" (builtins.toJSON settings.worker);
        after =
          ["tai-yandex-music.service"]
          ++ map (name: "${name}.service") daemons
          ++ lib.optionals albums ["prowlarr.service" "lidarr.service"];
        serviceConfig =
          shared
          // {
            Type = "oneshot";
            User = owner;
            Group = "media";
            StateDirectory = "tai-music-fetch";
            StateDirectoryMode = "0700";
            LoadCredential = lib.optionals albums (layout.xmlCredentials ["prowlarr" "lidarr"]);
            ExecStart = "${cmd} run";
            ReadWritePaths = [target];
            IPAddressDeny = ["any"];
            IPAddressAllow = ["localhost"];
            TimeoutStartSec = "40min";
            Nice = 15;
          };
      };
    };
    systemd.timers.tai-music-fetch = {
      wantedBy = ["timers.target"];
      timerConfig = {
        OnActiveSec = "45s";
        OnUnitInactiveSec = "5min";
        AccuracySec = "10s";
      };
    };
  };
}
