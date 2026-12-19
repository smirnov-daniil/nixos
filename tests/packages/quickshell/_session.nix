{
  pkgs,
  shell,
}: let
  inherit (pkgs.lib) getExe;
  lock = import ../../../nixos/features/_session-lock.nix {inherit pkgs shell;};
  test = pkgs.writeShellScript "quickshell-session-test" ''
    set -eu
    export HOME="$TMPDIR/home" LC_ALL=C.UTF-8
    export XDG_RUNTIME_DIR="$TMPDIR/runtime"
    export WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1
    export QT_QPA_PLATFORM=wayland QT_QUICK_BACKEND=software
    export DBUS_SYSTEM_BUS_ADDRESS="unix:path=$TMPDIR/absent"
    mkdir -m700 "$HOME" "$XDG_RUNTIME_DIR"
    echo 'output * resolution 1024x768' > sway.conf
    ${pkgs.sway-unwrapped}/bin/sway -c "$PWD/sway.conf" >sway.log 2>&1 &
    compositor=$!
    for _ in {1..100}; do
      for socket in "$XDG_RUNTIME_DIR"/wayland-*; do
        if test -S "$socket"; then
          export WAYLAND_DISPLAY="''${socket##*/}"
          break 2
        fi
      done
      sleep 0.05
    done
    test -n "''${WAYLAND_DISPLAY:-}" || { cat sway.log; exit 1; }
    qs=${getExe shell}
    "$qs" >shell.log 2>&1 &
    panel=$!
    trap 'kill "$panel" "$compositor" 2>/dev/null || true' EXIT
    until "$qs" ipc call lock secure > state 2>/dev/null; do
      if ! kill -0 "$panel" || ((SECONDS > 12)); then cat shell.log; exit 1; fi
      sleep 0.1
    done
    grep -Fxq false state
    for key in f а Return Escape; do
      echo "Shortcut key $key"
      "$qs" ipc call shortcuts toggle '{"menu":[{"key":"f","ru":"а","desc":"Check","argv":["${pkgs.coreutils}/bin/touch","'"$PWD"'/menu worked"]}]}'
      sleep 0.3
      if test "$key" = Return || test "$key" = Escape; then
        ${getExe pkgs.wtype} -s 250 -k "$key" -s 100
      else
        ${getExe pkgs.wtype} -s 250 "$key" -s 100
      fi
      if test "$key" = Escape; then
        sleep 0.1
        test ! -f 'menu worked'
        continue
      fi
      for _ in {1..50}; do
        test -f 'menu worked' && break
        sleep 0.05
      done
      test -f 'menu worked' || { cat shell.log; exit 1; }
      mv 'menu worked' "$key"
    done
    ${getExe lock} || { cat shell.log; exit 1; }
    test "$("$qs" ipc call lock secure)" = true
    if grep -E 'TypeError|ReferenceError|Failed to load configuration' shell.log; then exit 1; fi
    touch "$out"
  '';
in
  pkgs.runCommand "quickshell-session" {} ''
    timeout 45 ${pkgs.dbus}/bin/dbus-run-session --config-file=${pkgs.dbus}/share/dbus-1/session.conf --dbus-daemon=${pkgs.dbus}/bin/dbus-daemon -- ${test}
  ''
