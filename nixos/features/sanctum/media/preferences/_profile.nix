{
  pkgs,
  ruTracker ? null,
}: let
  inherit (pkgs) lib;
  python = pkgs.python3.withPackages (p: [p.ruamel-yaml]);
  netflin = pkgs.fetchurl {
    name = "Netflin.css";
    url = "https://raw.githubusercontent.com/ahza-code/Netflin/v1.2.5/Theme/Netflin.css";
    hash = "sha256-b8KS0W5+e3uOfUzSiojS/JWPsUzLxxP4VrNuqnBWb30=";
  };
  kefinRoot = "https://cdn.jsdelivr.net/gh/ranaldsgift/KefinTweaks@v0.5.3/";
  plugin = name: version: url: hash: {
    directory = "${name}_${version}";
    archive = pkgs.fetchurl {
      inherit url hash;
      name = (lib.replaceStrings [" "] [""] name) + ".zip";
    };
  };
  preferences =
    {
      lidarr = {
        profiles = ["Any" "Lossless"];
        preferred = [6 21];
      };
      jellyfin = {
        language = "ru";
        country = "RU";
        audio = "rus";
        subtitles = "rus";
        playDefaultAudioTrack = false;
        internetLibraries = ["Movies" "Сериалы" "Shows" "Series"];
        css = netflin;
        plugins = [
          (plugin "Intro Skipper" "12.0.8.0"
            "https://github.com/intro-skipper/intro-skipper/releases/download/12.0/v12.0.8.0/intro-skipper-v12.0.8.0.zip"
            "sha256-qJjy5FGlQh4C0J77nBHX/jIm6hImBSYKPFeBHOAZY/8=")
          (plugin "Jellyfin Enhanced" "12.19.0.0"
            "https://github.com/n00bcodr/Jellyfin-Enhanced/releases/download/12.19.0.0/Jellyfin.Plugin.JellyfinEnhanced_12.0.0.zip"
            "sha256-V/tfmjhhX7DTf0dr9DWztFLTSw3QtJ9400DZS6G573w=")
          (plugin "File Transformation" "3.0.3.0"
            "https://github.com/IAmParadox27/jellyfin-plugin-file-transformation/releases/download/3.0.3.0/Release-12.4.0.zip"
            "sha256-xgiyzPgCos1fpIYyVlSIo/DTrFLLtRqeoMG4hJ+IGek=")
          (plugin "Media Bar" "3.0.2.0"
            "https://github.com/IAmParadox27/jellyfin-plugin-media-bar/releases/download/3.0.2.0/Release-12.4.0.zip"
            "sha256-OaWOJkTMUTprrLF6tI3qBiqyiNTp1eRg1UKe9fa7550=")
          (plugin "JavaScript Injector" "4.2.0.0"
            "https://github.com/n00bcodr/Jellyfin-JavaScript-Injector/releases/download/4.2.0.0/Jellyfin.Plugin.JavaScriptInjector_12.0.0.zip"
            "sha256-AEE+BebTkUtnWsYVUF6+bLHDxCR8udEs+HV3DLy+xbY=")
        ];
        kefin =
          (lib.importJSON ./kefin.json)
          // {
            kefinTweaksRoot = kefinRoot;
            kefinTweaksRootResolved = kefinRoot;
          };
      };
      sonarr = {
        format = "Prefer Russian audio";
        language = 11;
        score = 100;
      };
      radarr.language = 11;
      bazarr = {
        profile = "Russian";
        language = "ru";
        general = {
          enabled_providers = ["subf2m" "yifysubtitles" "gestdown"];
          single_language = false;
          subfolder = "current";
          use_embedded_subs = true;
          movie_default_enabled = true;
          serie_default_enabled = true;
        };
      };
      seerr = {
        locale = "ru";
        proxy = false;
      };
    }
    // lib.optionalAttrs (ruTracker != null) {
      prowlarr =
        ruTracker
        // {
          indexer = "rutracker";
          implementation = "FlareSolverr";
        };
    };
  configs = lib.mapAttrs (name: value: pkgs.writeText "${name}-preferences.json" (builtins.toJSON value)) preferences;
  script = name:
    if name == "lidarr"
    then ./lidarr-apply.py
    else ./apply.py;
in {
  inherit configs python script;
  command = name: state: "${python}/bin/python3 -I -B ${script name} ${name} ${state}/${name} ${configs.${name}}";
}
