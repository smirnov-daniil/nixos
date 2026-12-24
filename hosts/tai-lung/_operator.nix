{
  config,
  lib,
  ...
}: let
  services = [
    "bazarr"
    "croc"
    "flaresolverr"
    "glances"
    "homepage-dashboard"
    "jellyfin"
    "jellystat"
    "lidarr"
    "microbin"
    "navidrome"
    "navidrome-public"
    "nginx"
    "prowlarr"
    "qbittorrent"
    "radarr"
    "recyclarr"
    "restic-backups-tai-media"
    "scrutiny"
    "scrutiny-collector"
    "seerr"
    "skinem-gateway"
    "skinem-health"
    "skinem-server"
    "sonarr"
    "tai-albums"
    "tai-beets"
    "tai-media-report"
    "tai-music-fetch"
    "tai-soul"
    "tai-yandex-music"
    "trackfs"
    "ttyd"
    "ttyd-auth"
    "unpackerr"
    "updaterr"
    "uptime-kuma"
    "vaultwarden"
  ];
  enabled = lib.filter (name: config.systemd.services.${name}.enable or false) services;
  units = map (name: "${name}.service") enabled ++ lib.optional config.services.cockpit.enable "cockpit.socket";
  commands = unit:
    map (command: {
      command = "/run/current-system/sw/bin/${command}";
      options = ["NOPASSWD" "NOSETENV"];
    }) [
      "systemctl start ${unit}"
      "systemctl stop ${unit}"
      "systemctl restart ${unit}"
      "journalctl --no-pager -u ${unit}"
    ];
in {
  users.users.operator = {
    isNormalUser = true;
    hashedPassword = "!";
    homeMode = "0700";
  };
  sanctum.terminalUser = "operator";
  security.sudo.extraRules = lib.optional (units != []) {
    users = ["operator"];
    runAs = "root";
    commands = lib.concatMap commands units;
  };
}
