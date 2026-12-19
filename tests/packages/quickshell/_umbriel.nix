{
  pkgs,
  session,
}: let
  inherit (pkgs.lib) getExe;
  umbriel = session.programs.umbriel.package;
  config = session.environment.etc."xdg/umbriel/config.toml".source;
  qs = getExe session.desktop-session.quickshellPackage;
in
  pkgs.testers.runNixOSTest {
    name = "umbriel-session";
    qemu.forceAccel = true;
    nodes.machine = {
      networking.useDHCP = false;
      virtualisation = {
        memorySize = 1856;
        cores = 4;
      };
      users.users.desktop = {
        isNormalUser = true;
        extraGroups = ["seat"];
      };
      services.seatd.enable = true;
      services.udev.extraRules = ''KERNEL=="udmabuf", GROUP="seat", MODE="0660"'';
      systemd.services.seatd.environment.SEATD_VTBOUND = "0";
      systemd.services.test-session = {
        requires = ["seatd.service"];
        after = ["seatd.service"];
        path = [umbriel pkgs.foot pkgs.dbus];
        serviceConfig = {
          User = "desktop";
          RuntimeDirectory = "desktop";
          RuntimeDirectoryMode = "0700";
          ExecStart = "${pkgs.dbus}/bin/dbus-run-session -- ${getExe umbriel} -c ${config}";
        };
        environment = {
          SHELL = "${pkgs.bash}/bin/bash";
          XDG_RUNTIME_DIR = "/run/desktop";
          WLR_BACKENDS = "headless,libinput";
          WLR_HEADLESS_OUTPUTS = "2";
          WLR_RENDERER_ALLOW_SOFTWARE = "1";
          WLR_RENDERER_FORCE_SOFTWARE = "1";
          LIBGL_ALWAYS_SOFTWARE = "1";
          LIBSEAT_BACKEND = "seatd";
          __EGL_VENDOR_LIBRARY_DIRS = "${pkgs.mesa}/share/glvnd/egl_vendor.d";
          LIBGL_DRIVERS_PATH = "${pkgs.mesa}/lib/dri";
          FONTCONFIG_FILE = pkgs.makeFontsConf {fontDirectories = [pkgs.dejavu_fonts];};
          QT_QPA_PLATFORM = "wayland";
          QT_QUICK_BACKEND = "software";
        };
      };
    };
    testScript = ''
      from datetime import timedelta
      import json

      timeout = timedelta(seconds=30)
      def desktop(command):
          return f"su desktop -c 'export XDG_RUNTIME_DIR=/run/desktop WAYLAND_DISPLAY=wayland-0; {command}'"

      def wait(command):
          machine.wait_until_succeeds(desktop(command), timeout=timeout)

      def focused(app):
          wait('${getExe umbriel} focused-window --json | grep -F ' + app)

      machine.start()
      machine.wait_for_unit("multi-user.target")
      machine.wait_for_file("/dev/udmabuf", timeout=timeout)
      machine.succeed("systemctl start test-session")
      wait("${qs} ipc call lock secure | grep -Fxq false")
      machine.send_key("meta_l-d")
      wait("${getExe umbriel} layers --json | ${getExe pkgs.jq} -e \"any(.[]; .focused)\"")
      machine.send_key("f")
      focused("foot")
      machine.succeed(desktop("${getExe pkgs.foot} --app-id editor --title Notes sleep 60 >/dev/null 2>&1 </dev/null &"))
      focused("editor")
      machine.send_key("meta_l-tab")
      wait("${getExe umbriel} layers --json | ${getExe pkgs.jq} -e \"any(.[]; .focused)\"")
      machine.send_chars("foot")
      machine.send_key("ret")
      focused("foot")
      machine.send_key("meta_l-spc")
      keyboard = json.loads(machine.succeed(desktop("timeout 2 ${getExe umbriel} subscribe keyboard_layout | head -1")))
      assert keyboard["data"]["current_index"] == 1
      machine.succeed(desktop("${qs} ipc call lock lock"))
      wait("${qs} ipc call lock secure | grep -Fxq true")
    '';
  }
