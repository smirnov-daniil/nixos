{...}: {
  perSystem = {pkgs, ...}: let
    settings = import ../nixos/features/sanctum/media/preferences/_profile.nix {
      inherit pkgs;
      flareSolverrIndexers = ["rutracker" "noname"];
      internetLibraries = ["Movies" "Shows"];
      videoProfiles = ["Any" "Test profile"];
    };
    scripts = pkgs.writeText "media-scripts.json" (builtins.toJSON (pkgs.lib.mapAttrs (name: _: settings.script name) settings.configs));
    configs = pkgs.writeText "media-preferences.json" (builtins.toJSON settings.configs);
  in {
    checks.tai-lung-media-preferences = pkgs.runCommand "tai-lung-media-preferences" {} ''
      ${settings.python}/bin/python3 -I -B ${./media-preferences.py} ${scripts} ${configs}
      touch "$out"
    '';
  };
}
