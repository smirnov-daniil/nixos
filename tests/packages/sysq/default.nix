{...}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    inherit (self'.packages) sysq;
    inherit (sysq) python;
  in {
    checks.sysq =
      pkgs.runCommand "sysq-tests" {
        nativeBuildInputs = with pkgs; [python bash coreutils findutils gawk gnugrep gnused gum jq shellcheck sqlite zsh];
        SYSQ_TEST_EXECUTABLE = "${sysq}/bin/sysq";
      } ''
        ${import ../_python-source.nix ./.}
        python3 -B -m unittest discover -v
        shellcheck -s bash sysq.sh
        zsh -n sysq.zsh
        touch "$out"
      '';
  };
}
