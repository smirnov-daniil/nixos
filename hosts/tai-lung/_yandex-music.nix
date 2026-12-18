{
  config,
  pkgs,
  ...
}: let
  python = import ./_yandex-python.nix pkgs;
  command = "${python}/bin/python3 -I -B ${./media/yandex-music.py}";
  user = config.preferences.user.name;
  inherit (config.sanctum.media) stateDir mediaDir;
  playlists = "${mediaDir}/music/Playlists";
  credential = "/var/lib/tai-media-keys/yandex-music";
in {
  environment.systemPackages = [
    (pkgs.writeShellScriptBin "tai-yandex-login" ''
      set -eu
      umask 077
      ulimit -c 0
      test -t 0 && test -t 1 || exit 1
      ${command} login ${credential} ${pkgs.systemd}/bin/systemd-creds
      exec ${pkgs.systemd}/bin/systemctl start tai-yandex-music.service
    '')
  ];
  systemd.tmpfiles.rules = ["d ${playlists} 2750 ${user} media -"];
  systemd.services.tai-yandex-music = {
    description = "Match Yandex Music likes with the Navidrome library";
    after = ["network-online.target" "trackfs.service"];
    wants = ["network-online.target"];
    requires = ["trackfs.service"];
    unitConfig = {
      ConditionPathExists = ["${stateDir}/.enabled" credential];
      RequiresMountsFor = [playlists];
    };
    serviceConfig = {
      Type = "oneshot";
      User = user;
      Group = "media";
      LoadCredentialEncrypted = ["yandex-music:${credential}"];
      StateDirectory = "tai-yandex-music";
      StateDirectoryMode = "0700";
      ExecStart = "${command} sync ${playlists}";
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
      OnCalendar = "*-*-* 04:45:00";
      Persistent = true;
    };
  };
}
