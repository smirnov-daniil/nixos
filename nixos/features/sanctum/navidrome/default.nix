import ../_service.nix "navidrome" ({
  config,
  lib,
  pkgs,
  sanctum,
  ...
}: let
  server = config.services.navidrome;
  published = sanctum.nginx.enable or false;
  integrated = sanctum.media.enable or false;
  trackfs = integrated && sanctum.media.trackfs.enable;
  library = "${sanctum.media.mediaDir}/music";
in {
  registry = {
    domain = lib.mkDefault "navidrome.${sanctum.domain}";
    port = server.settings.Port;
  };

  config = {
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
        if (!-f /run/navidrome-public/ready) { return 503; }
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
          then "/run/trackfs/view:${library}"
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
        RuntimeDirectory = "navidrome-public";
        ProtectSystem = "strict";
        PrivateNetwork = true;
        Type = "simple";
        RemainAfterExit = true;
      };
      script = ''
        until [ "$(${pkgs.sqlite}/bin/sqlite3 -readonly ${lib.escapeShellArg "${server.settings.DataFolder or "/var/lib/navidrome"}/navidrome.db"} 'SELECT EXISTS(SELECT 1 FROM user WHERE is_admin = 1)')" = 1 ]; do
          sleep 10
        done
        touch /run/navidrome-public/ready
      '';
    };
  };
})
