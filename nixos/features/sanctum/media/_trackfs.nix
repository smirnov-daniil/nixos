{self}: {
  config,
  lib,
  utils,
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
  enabled = media.enable && cfg.enable;
  mode =
    if cfg.strictLidarr
    then "strict"
    else "fallback";
in {
  options.nixflix.lidarr.package = lib.mkOption {
    apply = package:
      if !enabled
      then package
      else
        (pkgs.writeShellScriptBin "Lidarr" ''
          exec ${pkgs.python3}/bin/python3 -I -B ${../../../../packages/trackfs/lidarr.py} ${lib.getExe pkgs.bubblewrap} ${mount} ${lib.escapeShellArg library} ${mode} ${lib.getExe package} "$@"
        '').overrideAttrs {name = "trackfs-lidarr";};
  };
  options.sanctum.media.trackfs = {
    enable = lib.mkEnableOption "a read-only track view of CUE albums";
    folder = lib.mkOption {
      type = lib.types.strMatching "[^/:\n]+";
      default = lib.removeSuffix "\n" (builtins.readFile ../../../../packages/trackfs/default-folder);
      description = "Reserved directory for CUE images from downloads.";
    };
    strictLidarr = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Require a complete read-only TrackFS view before starting Lidarr.";
    };
  };

  config = lib.mkIf enabled (lib.mkMerge [
    {
      assertions = [
        {
          assertion = !lib.elem cfg.folder ["." ".."];
          message = "sanctum.media.trackfs paths must stay inside the music library.";
        }
      ];
    }
    (import ./_trackfs-runtime.nix {
      inherit lib pkgs utils trackfs library downloads mount ready catalogs setup requiredPaths;
      inherit (cfg) folder strictLidarr;
    })
  ]);
}
