{
  config,
  lib,
  pkgs,
  ...
}: let
  media = config.sanctum.media;
  cfg = media.preferences;
  layout = import ./_layout.nix {inherit config lib;};
  settings = import ./preferences/_profile.nix {
    inherit pkgs;
    inherit (cfg) flareSolverrIndexers videoProfiles;
    internetLibraries = lib.unique (layout.videoLibraries ++ cfg.extraVideoLibraries);
  };
  selected = cfg.applications ++ lib.optional (cfg.flareSolverrIndexers != []) "prowlarr";
  jellyfin = config.nixflix.jellyfin;
  plugins = [
    "File Transformation"
    "Intro Skipper"
    "JavaScript Injector"
    "Jellyfin Enhanced"
    "Media Bar"
  ];
  plugin = name: jellyfin.plugins.${name}.package or null;
  installPlugin = name: let
    pkg = plugin name;
    destination = "${jellyfin.dataDir}/plugins/${name}_${pkg.version}";
  in "${pkgs.rsync}/bin/rsync -rc --mkpath --exclude=/meta.json ${pkg.src}/ ${builtins.toJSON (destination + "/")}";
  index = "${pkgs.jellyfin-web}/share/jellyfin-web/index.html";
  patchedIndex = pkgs.runCommand "jellyfin-index.html" {} ''
    sed "s#</head>#<script src=\"configurationpage?name=skip-intro-button.js\"></script></head>#" ${index} > $out
    grep -q 'skip-intro-button.js' $out
  '';

  names = lib.types.listOf lib.types.nonEmptyStr;
in {
  options.sanctum.media.preferences = {
    applications = lib.mkOption {
      type = lib.types.listOf (lib.types.enum ["bazarr" "jellyfin" "lidarr" "radarr" "seerr" "sonarr"]);
      default = [];
      description = "Existing applications to update with the Russian media and lossless music preferences at startup.";
    };
    flareSolverrIndexers = lib.mkOption {
      type = names;
      default = [];
      description = "Unique name tokens identifying indexers that use the existing FlareSolverr proxy tag.";
    };
    videoProfiles = lib.mkOption {
      type = names;
      default = ["Any"] ++ lib.optional media.recyclarr.enable media.recyclarr.profileName;
      description = "Radarr and Sonarr profiles managed by the language preferences.";
    };
    extraVideoLibraries = lib.mkOption {
      type = names;
      default = [];
      description = "Existing video libraries in addition to those defined by Nixflix.";
    };
  };

  config = lib.mkIf (media.enable && selected != []) {
    assertions =
      [
        {
          assertion = selected == lib.unique selected;
          message = "sanctum.media.preferences: select each application only once.";
        }
        {
          assertion = !media.configureApplications;
          message = "sanctum.media.preferences requires application-owned state. Configure a fresh installation with Nixflix.";
        }
        {
          assertion = !(lib.elem "jellyfin" selected) || jellyfin.package == pkgs.jellyfin;
          message = "sanctum.media.preferences: the Intro Skipper web patch requires the matching pkgs.jellyfin and pkgs.jellyfin-web.";
        }
      ]
      ++ lib.optionals (lib.elem "jellyfin" selected) (map (name: {
          assertion = let pkg = plugin name; in pkg != null && pkg ? src && pkg ? version;
          message = "sanctum.media.preferences: no packaged ${name} compatible with Jellyfin ${jellyfin.package.version}.";
        })
        plugins);
    systemd.services = lib.genAttrs selected (name: {
      serviceConfig = {
        BindReadOnlyPaths = lib.mkIf (name == "jellyfin") ["${patchedIndex}:${index}"];
        ExecStartPre = let
          configure = [(settings.command name media.stateDir)];
        in
          if name == "jellyfin"
          then lib.mkForce (configure ++ map installPlugin plugins)
          else lib.mkAfter configure;
      };
    });
  };
}
