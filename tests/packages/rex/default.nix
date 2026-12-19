{inputs, ...}: {
  perSystem = {
    pkgs,
    system,
    self',
    ...
  }: let
    inherit (pkgs) lib;
    inherit (self'.packages) rex rex-tui;
  in {
    checks =
      lib.mapAttrs' (name: value: {
        name = "rex-${name}";
        inherit value;
      })
      inputs.rex.checks.${system}
      // {
        rex-session = pkgs.runCommand "rex-session-check" {nativeBuildInputs = [pkgs.python3];} ''
          python3 ${./test_session.py} ${lib.getExe rex} ${lib.getExe rex-tui} ${lib.getExe pkgs.bashInteractive}
          touch "$out"
        '';
        rex-tui = pkgs.runCommand "rex-tui-check" {} ''
          export HOME="$TMPDIR/home"
          mkdir -p "$HOME"
          ${lib.getExe rex-tui} --version
          ${lib.getExe rex-tui} --help >/dev/null
          touch "$out"
        '';
      };
  };
}
