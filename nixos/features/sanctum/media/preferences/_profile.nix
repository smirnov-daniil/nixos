{
  pkgs,
  flareSolverrIndexers,
  videoProfiles,
  internetLibraries,
}: let
  inherit (pkgs) lib;
  language = "ru";
  arrLanguage = 11;
  trackLanguage = "rus";
  python = pkgs.python3.withPackages (p: [p.ruamel-yaml]);
  netflin = pkgs.fetchurl {
    name = "Netflin.css";
    url = "https://raw.githubusercontent.com/ahza-code/Netflin/v1.2.5/Theme/Netflin.css";
    hash = "sha256-b8KS0W5+e3uOfUzSiojS/JWPsUzLxxP4VrNuqnBWb30=";
  };
  kefinRoot = "https://cdn.jsdelivr.net/gh/ranaldsgift/KefinTweaks@v0.5.3/";
  preferences =
    {
      lidarr = {
        profiles = ["Any" "Lossless"];
        preferred = [6 21];
      };
      jellyfin = {
        inherit language internetLibraries;
        country = "RU";
        audio = trackLanguage;
        subtitles = trackLanguage;
        playDefaultAudioTrack = false;
        css = netflin;
        kefin =
          (lib.importJSON ./kefin.json)
          // {
            kefinTweaksRoot = kefinRoot;
            kefinTweaksRootResolved = kefinRoot;
          };
      };
      sonarr = {
        format = "Prefer Russian audio";
        language = arrLanguage;
        profiles = videoProfiles;
        score = 100;
      };
      radarr = {
        language = arrLanguage;
        profiles = videoProfiles;
      };
      bazarr = {
        profile = "Russian";
        inherit language;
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
        locale = language;
        proxy = false;
      };
    }
    // lib.optionalAttrs (flareSolverrIndexers != []) {
      prowlarr = {
        indexers = flareSolverrIndexers;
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
