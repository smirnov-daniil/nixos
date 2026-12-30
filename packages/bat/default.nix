{
  inputs,
  self,
  ...
}: {
  imports = [./integrations.nix];
  perSystem = {pkgs, ...}: let
    theme = pkgs.writeText "flake.tmTheme" (import ./theme.nix {
      inherit (pkgs) lib;
      inherit (self) theme;
    });
    assets = pkgs.runCommand "bat-flake-assets" {} ''
      mkdir -p source/themes
      cp ${theme} source/themes/flake.tmTheme
      BAT_CONFIG_PATH=/dev/null ${pkgs.bat}/bin/bat cache --build --source source --target "$out"
    '';
  in {
    packages.bat = inputs.wrappers.lib.wrapPackage {
      inherit pkgs;
      package = pkgs.bat;
      runtimeInputs = [pkgs.less];
      env = {
        BAT_CACHE_PATH = "${assets}";
        BAT_THEME = "flake";
      };
    };
  };
}
