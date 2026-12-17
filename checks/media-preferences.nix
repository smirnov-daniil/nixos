{...}: {
  perSystem = {pkgs, ...}: let
    settings = import ../hosts/tai-lung/media/_preferences.nix {inherit pkgs;};
    configs = pkgs.writeText "media-preferences.json" (builtins.toJSON settings.configs);
  in {
    checks.tai-lung-media-preferences = pkgs.runCommand "tai-lung-media-preferences" {} ''
      ${settings.python}/bin/python3 -I -B ${./media-preferences.py} ${../hosts/tai-lung/media/apply.py} ${configs}
      touch "$out"
    '';
  };
}
