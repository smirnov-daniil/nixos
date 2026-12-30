{
  pkgs,
  desktopSession,
}: let
  node = {
    mako ? false,
    waybar ? false,
  }: defaultSession: {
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
    desktop-session.cursor.size = 32;
    desktop.browser = lib.mkIf (!waybar) pkgs.hello;
    environment.etc."session-vars.json".text = builtins.toJSON {
      TERMINAL = lib.getExe pkgs.foot;
      FLAKE_TERMINAL_COMMAND = lib.escapeShellArgs config.desktop.terminal.command;
      BROWSER =
        if waybar
        then null
        else lib.getExe pkgs.hello;
      GTK_THEME = config.desktop-session.gtkTheme.name;
      XCURSOR_THEME = config.desktop-session.cursor.name;
      XCURSOR_SIZE = toString config.desktop-session.cursor.size;
    };
    desktop.enable = true;
    desktop.panel.quickshell.enable = !waybar;
    desktop.notifications.mako.enable = mako;
    desktop.panel.provider = lib.mkIf waybar {
      package = pkgs.waybar;
      lock = pkgs.writeShellScriptBin "desktop-lock" ''
        exec ${lib.getExe pkgs.swaylock} -f
      '';
    };
    security.pam.services.swaylock = lib.mkIf waybar {};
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
    environment.etc."session-panel".source = lib.getExe config.desktop.panel.provider.package;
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
      waybarfirst = node {
        mako = true;
        waybar = true;
      } "niri";
      nirifirst = node {} "niri";
      umbrielfirst = node {} "umbriel";
      makoniri = node {mako = true;} "niri";
      makoumbriel = node {mako = true;} "umbriel";
    };
    testScript = builtins.readFile ./desktop_login.py;
  }
