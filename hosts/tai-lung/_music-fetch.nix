{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (config.sanctum.media) mediaDir stateDir;
  python = pkgs.python3.withPackages (ps: [ps.fastbencode ps.requests ps.mutagen]);
  cmd = "${python}/bin/python3 -I -B ${./media/music-fetch.py}";
  base = "${mediaDir}/likes";
  target = "${mediaDir}/music/Yandex";
  key = "/var/lib/tai-media-keys/music-fetch";
  owner = config.preferences.user.name;
  guard = "browsec-guard.service";
  keys = "tai-fetch-key.service";
  shared = {
    UMask = "0027";
    ProtectSystem = "strict";
    ProtectHome = true;
    PrivateTmp = true;
    NoNewPrivileges = true;
    LimitCORE = 0;
    LoadCredentialEncrypted = ["music-fetch:${key}"];
  };
  gated = {
    ConditionPathExists = "${stateDir}/.enabled";
    RequiresMountsFor = [base target];
  };
  daemon = name: binary: {
    wantedBy = ["multi-user.target"];
    unitConfig = gated;
    after = [keys guard "browsec-tun.service" "network-online.target"];
    bindsTo = [guard];
    requires = [keys];
    wants = ["browsec-tun.service" "network-online.target"];
    serviceConfig =
      shared
      // {
        User = name;
        Group = "media";
        StateDirectory = name;
        StateDirectoryMode = "0700";
        WorkingDirectory = "/var/lib/${name}";
        ExecStart = "${cmd} ${name} ${binary}";
        Restart = "on-failure";
        RestartSec = 30;
        ReadWritePaths = ["${base}/${name}"];
        InaccessiblePaths = ["${mediaDir}/music" "${mediaDir}/downloads"];
        IPAddressDeny = ["10.0.0.0/8" "172.16.0.0/12" "192.168.0.0/16" "fc00::/7" "169.254.0.0/16" "fe80::/10"];
        IPAddressAllow = ["192.168.31.1/32"];
        Nice = 10;
      };
  };
in {
  services.browsec-headless.tun.users = lib.mkAfter ["tai-albums" "tai-soul"];
  users.users.tai-albums = {
    uid = 951;
    isSystemUser = true;
    group = "media";
  };
  users.users.tai-soul = {
    uid = 952;
    isSystemUser = true;
    group = "media";
  };
  systemd.tmpfiles.rules = [
    "d ${base} 0750 root media -"
    "d ${base}/tai-albums 2750 tai-albums media -"
    "d ${base}/tai-soul 2750 tai-soul media -"
    "d ${target} 2750 ${owner} media -"
  ];
  systemd.services = {
    tai-fetch-key = {
      requires = ["tai-media-keys.service"];
      after = ["tai-media-keys.service"];
      unitConfig = gated;
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        UMask = "0077";
      };
      script = ''
        set -euo pipefail
        if [[ ! -e ${key} ]]; then
          ${pkgs.openssl}/bin/openssl rand -hex 48 | ${pkgs.systemd}/bin/systemd-creds encrypt --with-key=host --name=music-fetch - ${key}.new
          mv -T ${key}.new ${key}
        fi
      '';
    };
    tai-albums = daemon "tai-albums" "${pkgs.qbittorrent-nox}/bin/qbittorrent-nox";
    tai-soul = daemon "tai-soul" "${pkgs.slskd}/bin/slskd";
    tai-music-fetch = {
      unitConfig = gated;
      after = [keys "tai-albums.service" "tai-soul.service" "prowlarr.service" "lidarr.service" "tai-yandex-music.service"];
      requires = [keys];
      serviceConfig =
        shared
        // {
          Type = "oneshot";
          User = owner;
          Group = "media";
          StateDirectory = "tai-music-fetch";
          StateDirectoryMode = "0700";
          LoadCredential = map (app: "${app}.xml:${stateDir}/${app}/config.xml") ["prowlarr" "lidarr"];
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
}
