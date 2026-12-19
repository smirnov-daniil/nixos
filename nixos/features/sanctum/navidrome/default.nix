import ../_service.nix "navidrome" ({
  config,
  lib,
  pkgs,
  sanctum,
  ...
}: let
  server = config.services.navidrome;
  published = (sanctum.nginx.enable or false) && sanctum.services.navidrome.reverseProxy;
  integrated = sanctum.media.enable or false;
  trackfs = integrated && sanctum.media.trackfs.enable;
  layout = import ../media/_layout.nix {inherit config lib;};
  library = layout.roots.lidarr;
  readyDir = "navidrome-public";
in {
  registry = {
    port = server.settings.Port;
  };

  config = {
    assertions = [
      {
        assertion = !integrated || !(server.settings ? MusicFolder);
        message = "sanctum.navidrome: the media stack supplies MusicFolder. Use sanctum.media.mediaDir or disable the stack before setting a standalone library.";
      }
      {
        assertion = !published || ((server.settings.BaseUrl or "") == "" && (server.settings.BaseURL or "") == "");
        message = "sanctum.navidrome: Sanctum publishes Navidrome at the root of its own domain.";
      }
    ];
    services.navidrome = {
      enable = true;
      group = lib.mkIf integrated "media";
      settings = {
        Address = "127.0.0.1";
        Scanner.Schedule = lib.mkDefault "@every 30m";
        EnableSharing = lib.mkDefault false;
        EnableDownloads = lib.mkDefault false;
      };
    };
    services.nginx.virtualHosts = lib.mkIf published {
      ${sanctum.services.navidrome.domain}.locations."/".extraConfig = ''
        access_log off;
        if (!-f /run/${readyDir}/ready) { return 503; }
        proxy_buffering off;
      '';
    };
    systemd.services.navidrome = lib.mkIf integrated {
      unitConfig.ConditionPathExists = sanctum.media.requiredPaths;
      after = lib.optional trackfs "trackfs.service";
      requires = lib.optional trackfs "trackfs.service";
      environment.ND_MUSICFOLDER = library;
      serviceConfig.BindReadOnlyPaths = [
        (
          if trackfs
          then "${layout.music}:${library}"
          else library
        )
      ];
    };
    systemd.services.navidrome-public = lib.mkIf published {
      wantedBy = ["navidrome.service"];
      after = ["navidrome.service"];
      bindsTo = ["navidrome.service"];
      partOf = ["navidrome.service"];
      serviceConfig = {
        User = server.user;
        Group = server.group;
        RuntimeDirectory = readyDir;
        ProtectSystem = "strict";
        PrivateNetwork = true;
        Type = "simple";
        Restart = "on-failure";
        RestartSec = 10;
      };
      script = ''
        set -eu
        while true; do
          if [ "$(${pkgs.sqlite}/bin/sqlite3 -readonly ${lib.escapeShellArg layout.navidromeDatabase} 'SELECT EXISTS(SELECT 1 FROM user WHERE is_admin = 1)')" = 1 ]; then
            test -f "$RUNTIME_DIRECTORY/ready" || touch "$RUNTIME_DIRECTORY/ready"
          else
            rm -f "$RUNTIME_DIRECTORY/ready"
          fi
          sleep 10
        done
      '';
    };
  };
})
