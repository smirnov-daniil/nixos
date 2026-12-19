{...}: {
  perSystem = {pkgs, ...}: let
    settings = import ../hosts/tai-lung/media/_preferences.nix {inherit pkgs;};
    scripts = pkgs.writeText "media-scripts.json" (builtins.toJSON (pkgs.lib.mapAttrs (name: _: settings.script name) settings.configs));
    configs = pkgs.writeText "media-preferences.json" (builtins.toJSON settings.configs);
  in {
    checks.tai-lung-media-preferences = pkgs.runCommand "tai-lung-media-preferences" {} ''
      ${settings.python}/bin/python3 -I -B ${./media-preferences.py} ${scripts} ${configs}
      touch "$out"
    '';
  };
}
