{self, ...}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    inherit (pkgs) lib;
    theme = pkgs.writeText "flake.tmTheme" (import ../../../packages/bat/_theme.nix {
      inherit lib;
      inherit (self) theme;
    });
  in {
    checks.bat-theme =
      pkgs.runCommand "bat-theme-tests" {
        nativeBuildInputs = [pkgs.python3];
        BAT_TEST_WRAPPER = pkgs.lib.getExe self'.packages.bat;
        BAT_TEST_UPSTREAM = pkgs.lib.getExe pkgs.bat;
        BAT_TEST_PALETTE = pkgs.writeText "bat-palette.json" (builtins.toJSON self.theme);
        BAT_TEST_THEME = theme;
      } ''
        python3 ${./test_theme.py}
        touch "$out"
      '';
    checks.bat-integrations =
      pkgs.runCommand "bat-integration-tests" {
        nativeBuildInputs = [
          pkgs.python3
          pkgs.man-db
          pkgs.groff
          self'.packages.batfd
          self'.packages.batgrep
          self'.packages.batman
          self'.packages.battail
          self'.packages.batwatch
        ];
        MANPAGER = lib.getExe self'.packages.bat-man-pager;
        MANROFFOPT = "-c";
        BAT_TEST_FZF_FILES = lib.getExe self'.packages.fzf-files;
        BAT_TEST_FZF = lib.getExe self'.packages.fzf;
        BAT_TEST_BAT = lib.getExe self'.packages.bat;
      } ''
        export HOME="$TMPDIR/home"
        mkdir -p "$HOME"
        python3 -B ${./test_integrations.py} -v
        touch "$out"
      '';
  };
}
