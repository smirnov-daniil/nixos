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
    checks.shell-scope =
      pkgs.runCommand "shell-scope" {
        nativeBuildInputs = [testPython pkgs.coreutils pkgs.gawk];
        ZSH_TEST_WRAPPER = lib.getExe self'.packages.environment;
        OTHER_SHELL = lib.getExe (self'.packages.environment.override {shell = pkgs.bashInteractive;});
      } ''
        cp ${./test_history.py} test_history.py
        cp ${./test_scope.py} test_scope.py
        python3 -B -m unittest test_scope -v
        touch "$out"
      '';
    checks.environment-completions =
      pkgs.runCommand "environment-completions" {
        nativeBuildInputs = [testPython pkgs.coreutils pkgs.gawk pkgs.gnugrep pkgs.gnused];
        TOOL_PATH = lib.makeBinPath (self'.packages.completions.paths ++ [pkgs.sqlite pkgs.fzf-zsh-plugin]);
        NATIVE_JJ = "${self'.packages.jujutsu}/share/zsh/site-functions/_jj";
        COMMANDS = "${self'.packages.completions}/commands";
        STANDALONE = lib.getExe self'.packages.zsh;
        BASH = pkgs.runtimeShell;
        ZSH_TEST_WRAPPER = lib.getExe self'.packages.environment;
      } ''
        cp ${./test_history.py} test_history.py
        cp ${./test_completions.py} test_completions.py
        python3 -B -m unittest test_completions -v
        touch "$out"
      '';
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
