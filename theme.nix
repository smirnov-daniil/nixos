{
  flake = {
    inherit (import ./lib/theme.nix (import ./profiles/theme.nix)) theme themeNoHash;
  };
}
