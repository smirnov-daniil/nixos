{...}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    inherit (self'.packages.tuicr-agent-review) python;
  in {
    checks.tuicr-agent-review =
      pkgs.runCommand "tuicr-agent-review-tests" {
        nativeBuildInputs = [python pkgs.git self'.packages.jujutsu];
      } ''
        ${import ../_python-source.nix ./.}
        cp ${../../../packages/tmux/repo.py} repo.py
        python3 -B -m unittest discover -v
        touch "$out"
      '';
  };
}
