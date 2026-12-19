{
  config,
  lib,
  pkgs,
  ...
}: let
  media = config.sanctum.media;
  cfg = media.preferences;
  settings = import ./preferences/_profile.nix {
    inherit pkgs;
    inherit (cfg) ruTracker;
  };
  selected = cfg.applications ++ lib.optional (cfg.ruTracker != null) "prowlarr";
  index = "${pkgs.jellyfin-web}/share/jellyfin-web/index.html";
  patchedIndex = pkgs.runCommand "jellyfin-index.html" {} ''
    sed "s#</head>#<script src=\"configurationpage?name=skip-intro-button.js\"></script></head>#" ${index} > $out
    grep -q 'skip-intro-button.js' $out
  '';

  id = lib.mkOption {type = lib.types.ints.positive;};
in {
  options.sanctum.media.preferences = {
    applications = lib.mkOption {
      type = lib.types.listOf (lib.types.enum ["bazarr" "jellyfin" "lidarr" "radarr" "seerr" "sonarr"]);
      default = [];
      description = "Existing applications to update with the Russian media and lossless music preferences at startup.";
    };
    ruTracker = lib.mkOption {
      type = lib.types.nullOr (lib.types.submodule {
        options = {
          indexerId = id;
          proxyId = id;
          tag = id;
        };
      });
      default = null;
      description = "IDs of an existing RuTracker indexer, FlareSolverr proxy and tag in Prowlarr.";
    };
  };

  config = lib.mkIf (media.enable && selected != []) {
    assertions = [
      {
        assertion = !media.configureApplications;
        message = "sanctum.media.preferences requires application-owned state. Configure a fresh installation with Nixflix.";
      }
    ];
    systemd.services = lib.genAttrs selected (name: {
      serviceConfig = {
        BindReadOnlyPaths = lib.mkIf (name == "jellyfin") ["${patchedIndex}:${index}"];
        ExecStartPre =
          (
            if name == "jellyfin"
            then lib.mkForce
            else lib.mkAfter
          ) [
            (settings.command name media.stateDir)
          ];
      };
    });
  };
}
