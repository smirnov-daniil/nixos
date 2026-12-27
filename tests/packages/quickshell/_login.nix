{
  pkgs,
  desktopSession,
}: let
  node = notifications: compositors: {
    pkgs,
    config,
    lib,
    ...
  }: {
    imports = [desktopSession];
    security.polkit.enablePkexecWrapper = true;
    networking.useDHCP = false;
    virtualisation = {
      cores = 4;
      memorySize = 3072;
    };
    desktop-session = {
      inherit compositors notifications;
      terminalPackage = pkgs.foot;
      browserPackage = null;
    };
    users.users.desktop = {
      uid = 1000;
      isNormalUser = true;
      linger = true;
      extraGroups = ["video"];
    };
    environment.systemPackages = with pkgs; [python3 wl-clipboard cliphist libnotify];
    environment.etc."session-panel".source = lib.getExe config.desktop-session.quickshellPackage;
    environment.etc."probe-session.py".source = ./probe_session.py;
    environment.sessionVariables = {
      LIBGL_ALWAYS_SOFTWARE = "1";
      QT_QUICK_BACKEND = "software";
    };
    services.udev.extraRules = ''KERNEL=="udmabuf", GROUP="video", MODE="0660"'';
    systemd.user.services.umbriel.environment = {
      WLR_BACKENDS = "headless";
      WLR_HEADLESS_OUTPUTS = "1";
      WLR_RENDERER_ALLOW_SOFTWARE = "1";
      WLR_RENDERER_FORCE_SOFTWARE = "1";
    };
  };
in
  pkgs.testers.runNixOSTest {
    name = "desktop-login";
    qemu.forceAccel = true;
    nodes = {
      nirifirst = node "quickshell" ["niri" "umbriel"];
      umbrielfirst = node "quickshell" ["umbriel" "niri"];
      makoniri = node "mako" ["niri" "umbriel"];
      makoumbriel = node "mako" ["umbriel" "niri"];
    };
    testScript = builtins.readFile ./desktop_login.py;
  }
