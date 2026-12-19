{...}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    inherit (self'.packages.luna-decisions-mcp) python;
  in {
    checks.luna-decisions-mcp =
      pkgs.runCommand "luna-decisions-mcp-tests" {
        nativeBuildInputs = [python];
      } ''
        ${import ../_python-source.nix ./.}
        python3 -B -m unittest discover -v
        touch "$out"
      '';
  };
}
