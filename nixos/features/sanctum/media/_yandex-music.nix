{
  config,
  pkgs,
  lib,
  ...
}: let
  python = import ./_yandex-python.nix pkgs;
  command = "${python}/bin/python3 -I -B ${./yandex-music.py}";
  media = config.sanctum.media;
  cfg = media.yandexMusic;
  inherit (cfg) user;
  inherit (media) mediaDir;
  mount =
    if media.trackfs.enable
    then "/run/trackfs/view"
    else "${mediaDir}/music";
  dependency =
    if media.trackfs.enable
    then "trackfs.service"
    else "nixflix-setup-dirs.service";
  playlists = "${mediaDir}/music/Playlists";
  credential = "/var/lib/tai-media-keys/yandex-music";
in {
  options.sanctum.media.yandexMusic = {
    enable = lib.mkEnableOption "daily export of liked tracks to a playlist and CSV files";
    user = lib.mkOption {type = lib.types.nonEmptyStr;};
    schedule = lib.mkOption {
      type = lib.types.str;
      default = "*-*-* 04:45:00";
    };
  };
  config = lib.mkIf (media.enable && cfg.enable) {
    assertions = [
      {
        assertion = config.users.users.${user}.isNormalUser or false;
        message = "sanctum.media.yandexMusic.user must be an existing normal account.";
      }
    ];
    environment.systemPackages = [
      (pkgs.writeShellScriptBin "tai-yandex-login" ''
        set -eu
        umask 077
        ulimit -c 0
        test -t 0 && test -t 1 || exit 1
        ${command} login ${credential} ${pkgs.systemd}/bin/systemd-creds ${lib.escapeShellArg config.sanctum.displayName}
        exec ${pkgs.systemd}/bin/systemctl start tai-yandex-music.service
      '')
    ];
    systemd.tmpfiles.rules = ["d /var/lib/tai-media-keys 0700 root root -" "d ${playlists} 2750 ${user} media -"];
    systemd.services.tai-yandex-music = {
      description = "Match Yandex Music likes with the Navidrome library";
      after = ["network-online.target" dependency];
      wants = ["network-online.target"];
      requires = [dependency];
      unitConfig = {
        ConditionPathExists = media.requiredPaths ++ [credential];
        RequiresMountsFor = [playlists];
      };
      serviceConfig = {
        Type = "oneshot";
        User = user;
        Group = "media";
        LoadCredentialEncrypted = ["yandex-music:${credential}"];
        StateDirectory = "tai-yandex-music";
        StateDirectoryMode = "0700";
        ExecStart = "${command} sync ${playlists} ${mount}";
        ReadWritePaths = [playlists];
        ProtectSystem = "strict";
        ProtectHome = true;
        NoNewPrivileges = true;
        PrivateTmp = true;
        UMask = "0077";
        LimitCORE = 0;
        Nice = 15;
        TimeoutStartSec = "45min";
      };
    };
    systemd.timers.tai-yandex-music = {
      wantedBy = ["timers.target"];
      timerConfig = {
        OnCalendar = cfg.schedule;
        Persistent = true;
      };
    };
  };
}
