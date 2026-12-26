{self, ...}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    settings = import ../../../packages/_editor-settings.nix self.theme;
    inherit (settings) keys nix;
    render = settings:
      builtins.readFile (import ../../../packages/kakoune/_kakrc.nix {
        inherit settings;
        inherit (pkgs) lib;
      });
    content = render settings;
    kakrc = pkgs.lib.splitString "\n" content;
    alternative = render (pkgs.lib.recursiveUpdate settings {
      keys.open = "o";
      keys.save = "W";
      nix.server = "nil";
      nix.formatter = "nixfmt";
      nix.formatterArgs = [];
    });
    formatter = pkgs.lib.concatMapStringsSep ", " builtins.toJSON ([nix.formatter] ++ nix.formatterArgs);
    expected = [
      "map global user <space> ': fzf-file<ret>' -docstring 'open file'"
      "map global user ${keys.save} ': write<ret>' -docstring 'write'"
      "map global user ${keys.quit} ': quit<ret>' -docstring 'quit'"
      "        [${nix.server}]"
      "        settings_section = \"${nix.server}\""
      "        [${nix.server}.settings.${nix.server}]"
      "        formatting.command = [${formatter}]"
    ];
  in {
    checks.kakoune-workflow = assert builtins.all (line: builtins.elem line kakrc) expected;
    assert builtins.hashString "sha256" content == "498a31f282e321cab3efce507afb66c7dcfece690dc6d72ecacaa2d97b4ac678";
    assert pkgs.lib.hasInfix "map global user o ': fzf-file<ret>'" alternative;
    assert pkgs.lib.hasInfix "map global user W ': write<ret>'" alternative;
    assert pkgs.lib.hasInfix "[nil.settings.nil]" alternative;
    assert pkgs.lib.hasInfix "formatting.command = [\"nixfmt\"]" alternative;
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
        KAK_TEST_FACES = ''
          face global PrimarySelection default,rgb:${self.themeNoHash.base02}
          face global comment rgb:${self.themeNoHash.base03}+i
          face global DiagnosticError default,default,rgb:${self.themeNoHash.base08}+c
        '';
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
