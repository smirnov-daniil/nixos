{...}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    inherit (pkgs) lib;
    configDir = "${../../../packages/quickshell}";
    routing = pkgs.writeShellScriptBin "browsec" ''
      set -eu
      case "$*" in
        enable) touch "$HOME/enabled" ;;
        disable) rm "$HOME/enabled" ;;
        'mode include') touch "$HOME/selected" ;;
        routing)
          mode=all
          rules='[]'
          if test -f "$HOME/selected"; then
            mode=include
            rules='[{"kind":"domain","value":"example.test","route":"de"}]'
          fi
          status='"enabled":false,"state":"disabled"'
          if test -f "$HOME/enabled"; then
            status='"enabled":true,"state":"connected","country":"de"'
          fi
          printf '{%s,"mode":"%s","rules":%s,"default":"best","countries":["de"]}\n' "$status" "$mode" "$rules"
          ;;
        *) exit 1 ;;
      esac
    '';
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
      export XDG_RUNTIME_DIR="$TMPDIR/runtime"
      mkdir -m700 "$XDG_RUNTIME_DIR" Services
      cp ${../../../packages/quickshell/Services}/Browsec{Request.qml,Routes.js} Services/
      substitute ${../../../packages/quickshell/Services/Browsec.qml} Services/Browsec.qml \
        --replace-fail /etc/browsec-desktop.json "$PWD/browsec-desktop.json"
      cp ${./routing.qml} shell.qml
      probe() {
        CLIENT="$1" timeout 10 ${pkgs.quickshell}/bin/qs -p "$PWD" >log 2>&1 || { cat log; exit 1; }
        grep -Fq "routing $2" log || { cat log; exit 1; }
      }
      PATH="${routing}/bin:$PATH" probe missing unavailable
      touch browsec-desktop.json
      probe missing unavailable
      PATH="${routing}/bin:$PATH" probe present verified
      touch "$out"
    '';
  };
}
