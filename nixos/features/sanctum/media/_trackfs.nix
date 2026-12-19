{self}: {
  config,
  lib,
  pkgs,
  ...
}: let
  media = config.sanctum.media;
  cfg = media.trackfs;
  layout = import ./_layout.nix {inherit config lib;};
  inherit (media) requiredPaths;
  inherit (self.packages.${pkgs.stdenv.hostPlatform.system}) trackfs;
  library = layout.roots.lidarr;
  downloads = layout.folder "lidarr";
  inherit (layout.trackfs) mount ready catalogs;
  inherit (layout) setup;
  mapping = pkgs.writeText "trackfs-layout.json" (builtins.toJSON {inherit (cfg) folder mappedAlbums;});
  bind = album: builtins.toJSON (lib.replaceStrings ["%"] ["%%"] "-${ready}/${album}:${library}/${album}");
in {
  options.sanctum.media.trackfs = {
    enable = lib.mkEnableOption "a read-only track view of CUE albums";
    folder = lib.mkOption {
      type = lib.types.strMatching "[^/:\n]+";
      default = "CUE Albums";
      description = "Reserved directory for CUE images from downloads.";
    };
    mappedAlbums = lib.mkOption {
      type = lib.types.listOf (lib.types.strMatching "[^/:\n]+/[^/:\n]+");
      default = [];
      description = "Verified artist/album paths exposed read-only inside Lidarr.";
    };
  };

  config = lib.mkIf (media.enable && cfg.enable) {
    assertions = [
      {
        assertion = lib.all (album: lib.all (part: !lib.elem part ["." ".."]) (lib.splitString "/" album)) (cfg.mappedAlbums ++ [cfg.folder]);
        message = "sanctum.media.trackfs paths must stay inside the music library.";
      }
      {
        assertion = cfg.mappedAlbums == lib.unique cfg.mappedAlbums && !lib.any (lib.hasPrefix "${cfg.folder}/") cfg.mappedAlbums;
        message = "sanctum.media.trackfs.mappedAlbums must be unique and separate from the CUE folder.";
      }
    ];
    programs.fuse = {
      enable = true;
      userAllowOther = true;
    };
    users.users.trackfs = {
      isSystemUser = true;
      group = "media";
    };
    systemd.services.trackfs = {
      description = "Read-only FLAC tracks for Jellyfin";
      after = [setup];
      requires = [setup];
      wantedBy = ["multi-user.target"];
      unitConfig = {
        ConditionPathExists = requiredPaths;
        RequiresMountsFor = [library downloads];
      };
      serviceConfig = {
        User = "trackfs";
        Group = "media";
        RuntimeDirectory = "trackfs";
        RuntimeDirectoryMode = "0750";
        CacheDirectory = "trackfs";
        CacheDirectoryMode = "0700";
        UMask = "0077";
        ExecStart = "${lib.getExe trackfs} ${library} ${downloads} ${mount} --allow-other --catalogs ${catalogs} --layout ${mapping}";
        Restart = "on-failure";
        RestartSec = 5;
      };
      environment = {
        PATH = lib.mkForce "/run/wrappers/bin:${lib.makeBinPath [pkgs.coreutils pkgs.util-linux]}";
        TMPDIR = "/var/cache/trackfs";
      };
      preStart = ''
        test -d ${library} && test -d ${downloads} || exit 1
        mkdir -p ${mount}
      '';
      postStart = ''
        for attempt in {1..100}; do
          if mountpoint -q ${mount}; then
            ln -s ${mount} ${ready}
            exit 0
          fi
          sleep 0.1
        done
        exit 1
      '';
      postStop = ''
        unlink ${ready} || true
        fusermount3 -uz ${mount} || true
      '';
    };
    systemd.services.lidarr = {
      after = ["trackfs.service"];
      wants = ["trackfs.service"];
      serviceConfig.BindReadOnlyPaths = map bind (cfg.mappedAlbums ++ [cfg.folder]);
    };
    systemd.services.jellyfin = {
      after = ["trackfs.service"];
      wants = ["trackfs.service"];
      serviceConfig.BindReadOnlyPaths = ["-${ready}:${library}"];
    };
  };
}
