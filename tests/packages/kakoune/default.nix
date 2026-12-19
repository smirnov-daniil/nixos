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
          pkgs.wl-clipboard
          pkgs.sway-unwrapped
          pkgs.xclip
          pkgs.xvfb-run
        ];
        KAK_TEST_REX = pkgs.lib.getExe self'.packages.rex;
        KAK_TEST_TUI = pkgs.lib.getExe self'.packages.rex-tui;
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
        ];
      } ''
        ${import ../_python-source.nix ./.}
        cp ${../rex/test_session.py} rex_fixture.py
        unset WAYLAND_DISPLAY
        xvfb-run -a python3 -B -m unittest discover -v
        shellcheck -s bash clipboard.sh
        touch "$out"
      '';
  };
}
