theme: let
  inherit (import ../../lib/theme.nix theme) colors;
  inherit (import ../../profiles/appearance.nix) fonts;
in
  colors
  // {
    fontFamily = fonts.mono;
    inherit (theme) base04;
  }
