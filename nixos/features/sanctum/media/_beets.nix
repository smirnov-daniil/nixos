{
  config,
  lib,
  pkgs,
  ...
}: let
  media = config.sanctum.media;
  inherit (media) mediaDir;
  beetConfig = pkgs.writeText "beets.yaml" (builtins.toJSON {
    directory = "${mediaDir}/music";
    library = "/var/lib/tai-beets/library.db";
    plugins = ["fetchart" "embedart"];
    import = {
      copy = true;
      move = false;
      write = true;
      quiet = true;
      quiet_fallback = "skip";
      duplicate_action = "skip";
      incremental = true;
      incremental_skip_later = true;
    };
    paths.default = "$albumartist/$album/$track $title";
    match.strong_rec_thresh = 0.04;
  });
in {
  options.sanctum.media.beets = {
    enable = lib.mkEnableOption "Beets imports from the music inbox";
    schedule = lib.mkOption {
      type = lib.types.str;
      default = "*-*-* *:23:00";
    };
  };

  config = lib.mkIf (media.enable && media.beets.enable) {
    systemd.tmpfiles.rules = ["d ${mediaDir}/music-inbox 2770 lidarr media -"];
    systemd.services.tai-beets = {
      unitConfig.ConditionPathExists = media.requiredPaths;
      startAt = media.beets.schedule;
      environment.HOME = "/var/lib/tai-beets";
      unitConfig.ConditionDirectoryNotEmpty = "${mediaDir}/music-inbox";
      serviceConfig = {
        Type = "oneshot";
        User = "lidarr";
        Group = "media";
        StateDirectory = "tai-beets";
        ExecStart = "${pkgs.beets}/bin/beet -c ${beetConfig} import -q ${mediaDir}/music-inbox";
        ProtectSystem = "strict";
        ReadWritePaths = ["${mediaDir}/music"];
        PrivateTmp = true;
        NoNewPrivileges = true;
        UMask = "0007";
        Nice = 15;
      };
    };
  };
}
