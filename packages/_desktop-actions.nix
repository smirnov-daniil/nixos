{
  self,
  pkgs,
  terminal,
  quickshell,
  windowsCommand ? null,
  ...
}: let
  inherit (pkgs) lib;
  qs = lib.getExe quickshell;
  # Media keys must not depend on session PATH — bare `wpctl` silently
  # fails when wireplumber's bin isn't in systemPackages.
  wpctl = "${pkgs.wireplumber}/bin/wpctl";
  playerctl = lib.getExe pkgs.playerctl;
  browser = "${self.packages.${pkgs.stdenv.hostPlatform.system}.zen-browser-plain}/bin/zen";
  ipc = target: "${qs} ipc call ${target} toggle";
  actions = {
    terminal = lib.escapeShellArg terminal;
    launcher = ipc "launcher";
    history = ipc "history";
    clipboard = ipc "clipboard";
    windows =
      if windowsCommand == null
      then ipc "windows"
      else windowsCommand;
    session = ipc "session";
    control = ipc "controlcenter";
    microphone = "${wpctl} set-mute @DEFAULT_AUDIO_SOURCE@ toggle";
    louder = "${wpctl} set-volume -l 1.4 @DEFAULT_AUDIO_SINK@ 5%+";
    quieter = "${wpctl} set-volume -l 1.4 @DEFAULT_AUDIO_SINK@ 5%-";
    mute = "${wpctl} set-mute @DEFAULT_AUDIO_SINK@ toggle";
    play = "${playerctl} play-pause";
    next = "${playerctl} next";
    previous = "${playerctl} previous";
    brighter = "${lib.getExe pkgs.brightnessctl} set 5%+";
    dimmer = "${lib.getExe pkgs.brightnessctl} set 5%-";
    screen = "${lib.getExe pkgs.grim} -l 0 - | ${pkgs.wl-clipboard}/bin/wl-copy";
    annotate = "${pkgs.wl-clipboard}/bin/wl-paste | ${lib.getExe pkgs.swappy} -f -";
    region = ''
      area=$(${lib.getExe pkgs.slurp} -w 0) || exit 0
      ${lib.getExe pkgs.grim} -g "$area" - | ${pkgs.wl-clipboard}/bin/wl-copy
    '';
    inherit browser;
    telegram = lib.getExe pkgs.telegram-desktop;
    discord = "${browser} https://discord.com/app";
    music = "${browser} https://music.youtube.com";
    audio = lib.getExe pkgs.pavucontrol;
  };
  scripts = lib.mapAttrs (name: body:
    pkgs.writeShellScript "desktop-${name}" ''
      set -eo pipefail
      ${body}
    '')
  actions;
  item = key: ru: desc: name: {
    inherit key ru desc;
    cmd = toString scripts.${name};
  };
  menu = [
    (item "c" "с" "Control center" "control")
    (item "n" "т" "Notifications" "history")
    (item "v" "м" "Clipboard" "clipboard")
    (item "w" "ц" "Windows" "windows")
    (item "f" "а" "Zen" "browser")
    (item "t" "е" "Telegram" "telegram")
    (item "d" "в" "Discord" "discord")
    (item "m" "ь" "YouTube Music" "music")
    (item "s" "ы" "Audio" "audio")
  ];
  fallback = self.mkWhichKeyExe pkgs (map (entry: removeAttrs entry ["ru"]) menu);
  commands =
    scripts
    // {
      menu = pkgs.writeShellScript "desktop-menu" ''
        ${qs} ipc call shortcuts toggle ${lib.escapeShellArg (builtins.toJSON {inherit menu;})} || exec ${fallback}
      '';
    };
  shortcuts = {
    "Mod+Return" = "terminal";
    "Mod+D" = "menu";
    "Mod+S" = "launcher";
    "Mod+N" = "history";
    "Mod+V" = "clipboard";
    "Mod+Tab" = "windows";
    "Mod+Escape" = "session";
    "Mod+Ctrl+V" = "microphone";
    "Mod+Ctrl+S" = "screen";
    "Mod+Shift+E" = "annotate";
    "Mod+Shift+S" = "region";
    XF86AudioRaiseVolume = "louder";
    XF86AudioLowerVolume = "quieter";
    XF86AudioMute = "mute";
    XF86AudioMicMute = "microphone";
    XF86AudioPlay = "play";
    XF86AudioPause = "play";
    XF86AudioNext = "next";
    XF86AudioPrev = "previous";
    XF86MonBrightnessUp = "brighter";
    XF86MonBrightnessDown = "dimmer";
  };
in {
  bindings = lib.mapAttrs (_: name: toString commands.${name}) shortcuts;
  clipboardWatcher = pkgs.writeShellApplication {
    name = "clipboard-watcher";
    runtimeInputs = [pkgs.cliphist pkgs.wl-clipboard];
    text = ''
      exec wl-paste --watch cliphist store
    '';
  };
}
