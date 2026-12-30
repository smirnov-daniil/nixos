{
  pkgs,
  shell,
}: let
  inherit (pkgs.lib) getExe;
  lock = import ../../../packages/_quickshell-lock.nix {inherit pkgs shell;};
  niri = pkgs.writeShellScriptBin "niri" ''
    case "$*" in
      'msg --json event-stream')
        echo '{"WorkspacesChanged":{"workspaces":[{"id":1,"idx":1,"name":"w0","is_active":true,"is_focused":true,"is_urgent":false,"output":"HEADLESS-1","active_window_id":42}]}}'
        echo '{"WindowsChanged":{"windows":[{"id":42,"app_id":"test","title":"Fixture","workspace_id":1,"is_focused":true,"is_urgent":false}]}}'
        echo '{"WindowLayoutsChanged":{"changes":[[42,{"tile_size":[800,600],"tile_pos_in_workspace_view":[-50,0]}]]}}'
        exec tail -f /dev/null
        ;;
      'msg action focus-window --id 42') touch "$HOME/focused" ;;
      *) exit 1 ;;
    esac
  '';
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
    export NIRI_SOCKET="$TMPDIR/mock" PATH="${niri}/bin:$PATH"
    mkdir -p "$HOME/.local/share/applications"
    printf '%s\n' '[Desktop Entry]' Type=Application Name=FixtureApp Icon=utilities-terminal StartupWMClass=test \
      "Exec=${pkgs.coreutils}/bin/touch $HOME/launched" > "$HOME/.local/share/applications/test.desktop"
    qs=${getExe shell}
    "$qs" >shell.log 2>&1 &
    panel=$!
    trap 'kill "$panel" "$compositor" 2>/dev/null || true' EXIT
    until "$qs" ipc call lock secure > state 2>/dev/null; do
      if ! kill -0 "$panel" || ((SECONDS > 12)); then cat shell.log; exit 1; fi
      sleep 0.1
    done
    grep -Fxq false state
    cc() { "$qs" ipc call controlcenter "$@"; }
    assert_state() { cc status | ${getExe pkgs.jq} -e "$1" >/dev/null; }
    test "$(cc setAwake true 30)" = true
    assert_state '.idleInhibited and (.awakeUntil > 0)'
    test "$(cc setAwake true 0)" = true
    assert_state '.idleInhibited and .awakeUntil == null'
    test "$(cc setAwake false 0)" = true
    test "$(cc setAwake true -1)" = false
    test "$(cc setNightTemperature 4200)" = true
    test "$(cc setNightTemperature 6501)" = false
    assert_state '(.idleInhibited | not) and .nightTemperature == 4200'
    if cc status | ${getExe pkgs.jq} -e '.dnd != null' >/dev/null; then
      test "$(cc setDnd true)" = true
      test "$(cc setDnd true)" = true
      assert_state '.dnd and .effectiveDnd'
      test "$(cc setDnd false)" = true
    else
      test "$(cc setDnd true)" = false
    fi
    cc openTab network
    ${getExe pkgs.wtype} -s 300 -k l -s 120
    assert_state '.tab == "bluetooth"'
    panel_edge() {
      ${getExe pkgs.grim} -t ppm -g '35,230 7x536' "$1.ppm"
    }
    panel_edge bluetooth
    ${getExe pkgs.wtype} -s 150 -k 4 -s 200
    assert_state '.tab == "system"'
    panel_edge system
    cmp bluetooth.ppm system.ppm || { echo "Control Center moved"; exit 1; }
    ${getExe pkgs.wtype} -s 150 -k 2 -s 200
    assert_state '.tab == "bluetooth"'
    cc openTab browsec
    ${getExe pkgs.wtype} -s 150 -k Escape -s 100
    assert_state '.tab == "network"'
    cc close
    assert_state '.tab == null'
    "$qs" ipc call launcher toggle
    ${getExe pkgs.wtype} -s 300 'FixtureApp' -s 100 -k Escape jki -M ctrl -k j -m ctrl -k Return -s 300
    test -f "$HOME/launched" || { cat shell.log; exit 1; }
    for mode in windows launcher; do
      "$qs" ipc call "$mode" toggle
      if test "$mode" = launcher; then
        ${getExe pkgs.wtype} -s 300 '@Fixture' -s 100 -k Escape jk
      fi
      ${getExe pkgs.wtype} -s 300 -k Return -s 150
      test -f "$HOME/focused" || { cat shell.log; exit 1; }
      rm "$HOME/focused"
    done
    "$qs" ipc call launcher toggle
    ${getExe pkgs.wtype} -s 300 '>звук' -s 100 -k Return -s 300 -k Tab hljk -k Escape
    "$qs" ipc call calendar toggle
    calendar() {
      ${getExe pkgs.grim} -t ppm -g '38,442 280x318' "$1.ppm"
    }
    ${getExe pkgs.wtype} -s 300
    calendar current
    ${getExe pkgs.wtype} -s 100 -k l -s 250
    calendar next
    if cmp -s current.ppm next.ppm; then echo 'Calendar did not advance'; exit 1; fi
    ${getExe pkgs.wtype} -s 100 -k h -s 250
    calendar previous
    cmp current.ppm previous.ppm
    ${getExe pkgs.wtype} -s 100 -k Escape
    "$qs" ipc call clipboard toggle
    ${getExe pkgs.wtype} -s 300 -k Tab -k Escape jk -k Escape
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
    if grep -E 'TypeError|ReferenceError|Failed to load configuration|Unable to assign|Binding loop' shell.log; then exit 1; fi
    touch "$out"
  '';
in
  pkgs.runCommand "quickshell-session" {} ''
    timeout 45 ${pkgs.dbus}/bin/dbus-run-session --config-file=${pkgs.dbus}/share/dbus-1/session.conf --dbus-daemon=${pkgs.dbus}/bin/dbus-daemon -- ${test}
  ''
