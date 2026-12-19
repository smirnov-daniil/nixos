{...}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: {
    checks.kakoune-workflow =
      pkgs.runCommand "kakoune-workflow-tests" {
        nativeBuildInputs = [
          (pkgs.python3.withPackages (ps: [ps.pyte]))
          pkgs.bash
          pkgs.shellcheck
          pkgs.tmux
          pkgs.wl-clipboard
          pkgs.sway-unwrapped
          pkgs.xclip
          pkgs.xvfb-run
        ];
        KAK_TEST_WRAPPER = pkgs.lib.getExe self'.packages.kakoune;
        KAK_TEST_SHELL = pkgs.lib.getExe pkgs.bash;
        KAK_TEST_SWAY = pkgs.lib.getExe pkgs.sway-unwrapped;
        KAK_TEST_POPUP_PATH = pkgs.lib.makeBinPath [
          pkgs.bash
          pkgs.coreutils
          pkgs.findutils
          pkgs.gnugrep
          pkgs.gnused
          pkgs.ncurses
          pkgs.tmux
        ];
      } ''
        ${import ../_python-source.nix ./.}
        unset WAYLAND_DISPLAY
        xvfb-run -a python3 -B -m unittest discover -v
        shellcheck -s bash clipboard.sh
        touch "$out"
      '';
  };
}
