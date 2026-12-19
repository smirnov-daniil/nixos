{...}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    inherit (pkgs) lib;
    histdb = self'.packages.zsh-histdb;
    testPython = pkgs.python3.withPackages (p: [p.pyte]);
  in {
    checks.zsh-history =
      pkgs.runCommand "zsh-history-tests" {
        nativeBuildInputs = [testPython pkgs.zsh pkgs.sqlite pkgs.coreutils];
        HISTDB_TEST_SCRIPT = "${histdb}/share/zsh-histdb/histdb-fzf.zsh";
        HISTDB_TEST_BACKEND = "${histdb}/share/zsh-histdb/sqlite-history.zsh";
        ZSH_TEST_WRAPPER = lib.getExe self'.packages.zsh;
      } ''
        ${import ../_python-source.nix ./.}
        python3 -B -m unittest test_history -v
        touch "$out"
      '';
  };
}
