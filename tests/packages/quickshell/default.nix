{...}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    inherit (pkgs) lib;
    configDir = "${../../../packages/quickshell}";
    sources = lib.fileset.toSource {
      root = ../../..;
      fileset = lib.fileset.unions [../../../packages/quickshell/Services ./.];
    };
  in {
    checks.quickshell-config = let
      shell = self'.packages.quickshellWrapped;
      closure = pkgs.closureInfo {rootPaths = [shell];};
    in
      pkgs.runCommand "quickshell-config" {} ''
        grep -Fxq '${configDir}' ${closure}/store-paths || {
          echo 'Quickshell configuration missing from the wrapper closure' >&2
          exit 1
        }
        test -f ${configDir}/shell.qml
        test ${shell}/bin/qs -ef ${shell}/bin/quickshell
        touch "$out"
      '';

    checks.quickshell-wifi-vm = import ./_wifi.nix {inherit pkgs;};
    checks.quickshell-session = import ./_session.nix {
      inherit pkgs;
      shell = self'.packages.quickshellWrapped;
    };
    checks.quickshell-network = pkgs.runCommand "quickshell-network" {} ''
      export HOME="$TMPDIR" QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software
      export QML_IMPORT_PATH=${pkgs.qt6.qtdeclarative}/${pkgs.qt6.qtbase.qtQmlPrefix}
      ${pkgs.qt6.qtdeclarative}/bin/qmltestrunner -input ${sources}/tests/packages/quickshell
      touch "$out"
    '';
  };
}
