{
  pkgs,
  desktopSession,
}: let
  node = notifications: defaultSession: {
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
    desktop.foot.primary = true;
    desktop.enable = true;
    desktop-session = {inherit notifications;};
    programs.niri.enable = true;
    programs.umbriel.enable = true;
    services.displayManager = {inherit defaultSession;};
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
      nirifirst = node "quickshell" "niri";
      umbrielfirst = node "quickshell" "umbriel";
      makoniri = node "mako" "niri";
      makoumbriel = node "mako" "umbriel";
    };
    testScript = builtins.readFile ./desktop_login.py;
  }
