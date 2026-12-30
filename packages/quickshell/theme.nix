theme: let
  inherit (import ../../lib/theme.nix theme) colors;
  inherit (import ../../profiles/appearance.nix) fonts icons;
in
  colors
  // {
    nativeAppIconTheme = icons.name;
    fontFamily = fonts.mono;
    actionIcons = builtins.fromJSON (builtins.readFile ./actions.json);
    inherit (theme) base04;
  }
