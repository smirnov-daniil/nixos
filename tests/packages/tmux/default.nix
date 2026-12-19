{...}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    inherit (pkgs) lib;
    inherit (self'.packages) tmux tmux-exec tmux-project tmux-popup;
    testPython = pkgs.python3.withPackages (p: [p.pyyaml p.pyte]);
  in {
    checks.tmux-workflow =
      pkgs.runCommand "tmux-workflow-tests" {
        nativeBuildInputs = [testPython pkgs.devenv pkgs.zsh];
        TMUX_TEST_EXEC = lib.getExe tmux-exec;
        TMUX_TEST_PROJECT = lib.getExe tmux-project;
        ZSH_COMPLETION_HOOK = ../../../packages/zsh/project-environment.zsh;
        TMUX_TEST_WRAPPER = lib.getExe tmux;
        TMUX_TEST_POPUP = lib.getExe tmux-popup;
        TMUX_TEST_SHELL = lib.getExe pkgs.bash;
      } ''
        ${import ../_python-source.nix ./.}
        python3 -B -m unittest discover -v
        touch "$out"
      '';
  };
}
