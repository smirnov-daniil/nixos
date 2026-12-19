{
  config,
  lib,
  pkgs,
  ...
}: let
  media = config.sanctum.media;
  cfg = media.musicFetch;
  layout = import ./_layout.nix {inherit config lib;};
  settings = pkgs.writeText "music-fetch.json" (builtins.toJSON (import ./_music-settings.nix {inherit config lib;}));
  daemons = layout.downloaders;
  python = pkgs.python3.withPackages (ps: [ps.fastbencode ps.requests ps.mutagen]);
  cmd = "${python}/bin/python3 -I -B ${./music-fetch.py}";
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
  daemon = name: binary: {
    wantedBy = ["multi-user.target"];
    unitConfig = gated;
    environment.MUSIC_FETCH_CONFIG = settings;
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
        ExecStart = "${cmd} ${name} ${binary}";
        Restart = "on-failure";
        RestartSec = 30;
        ReadWritePaths = [layout.downloaderPaths.${name}];
        InaccessiblePaths = [layout.roots.lidarr layout.downloads];
        IPAddressDeny = ["10.0.0.0/8" "172.16.0.0/12" "192.168.0.0/16" "fc00::/7" "169.254.0.0/16" "fe80::/10"];
        IPAddressAllow = cfg.allowedNetworks;
        Nice = 10;
      };
  };
in {
  options.sanctum.media.musicFetch = {
    enable = lib.mkEnableOption "limited album and single-track downloads via Browsec";
    albumUid = lib.mkOption {type = lib.types.ints.positive;};
    soulUid = lib.mkOption {type = lib.types.ints.positive;};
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
    maxAlbums = lib.mkOption {type = lib.types.ints.unsigned;};
    maxTracks = lib.mkOption {type = lib.types.ints.unsigned;};
    reserveGiB = lib.mkOption {type = lib.types.ints.positive;};
    qbittorrentPort = lib.mkOption {
      type = lib.types.port;
      default = 8896;
    };
    peerPort = lib.mkOption {
      type = lib.types.port;
      default = 48996;
    };
    soulseekPort = lib.mkOption {
      type = lib.types.port;
      default = 5048;
    };
  };

  config = lib.mkIf (media.enable && cfg.enable) {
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
        assertion = cfg.albumUid != cfg.soulUid;
        message = "sanctum.media.musicFetch requires separate downloader accounts.";
      }
    ];
    sanctum.tcpPorts = {
      "musicFetch.qbittorrent" = [cfg.qbittorrentPort];
      "musicFetch.peer" = [cfg.peerPort];
      "musicFetch.soulseek" = [cfg.soulseekPort];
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
      tai-albums = daemon "tai-albums" "${pkgs.qbittorrent-nox}/bin/qbittorrent-nox";
      tai-soul = daemon "tai-soul" "${pkgs.slskd}/bin/slskd";
      tai-music-fetch = {
        path = [pkgs.flac];
        unitConfig = gated;
        environment.MUSIC_FETCH_CONFIG = settings;
        after = ["tai-albums.service" "tai-soul.service" "prowlarr.service" "lidarr.service" "tai-yandex-music.service"];
        serviceConfig =
          shared
          // {
            Type = "oneshot";
            User = owner;
            Group = "media";
            StateDirectory = "tai-music-fetch";
            StateDirectoryMode = "0700";
            LoadCredential = layout.xmlCredentials ["prowlarr" "lidarr"];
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
