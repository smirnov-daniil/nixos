{self, ...}: {
  perSystem = {pkgs, ...}: let
    expected = import ../tools/_catalog.nix {flake = self;};
  in {
    checks.documentation = assert pkgs.lib.assertMsg (builtins.readFile ../docs/catalog.md == expected) "Regenerate docs/catalog.md as described in docs/README.md";
      pkgs.runCommand "documentation" {} "touch $out";
  };
}
