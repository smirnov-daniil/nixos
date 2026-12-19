{
  self,
  pkgs,
  terminal,
  quickshell,
  browserPackage,
  telegramPackage,
  audioPackage,
  webApps,
}: let
  inherit (pkgs) lib;
  qs = lib.getExe quickshell;
  # Media keys must not depend on session PATH — bare `wpctl` silently
  # fails when wireplumber's bin isn't in systemPackages.
  wpctl = "${pkgs.wireplumber}/bin/wpctl";
  playerctl = lib.getExe pkgs.playerctl;
  browser = lib.getExe browserPackage;
  ipc = target: [qs "ipc" "call" target "toggle"];
  commands =
    (import ./_screenshots.nix {inherit pkgs;})
    // {
      terminal = [terminal];
      launcher = ipc "launcher";
      history = ipc "history";
      clipboard = ipc "clipboard";
      windows = ipc "windows";
      session = ipc "session";
      control = ipc "controlcenter";
      microphone = [wpctl "set-mute" "@DEFAULT_AUDIO_SOURCE@" "toggle"];
      louder = [wpctl "set-volume" "-l" "1.4" "@DEFAULT_AUDIO_SINK@" "5%+"];
      quieter = [wpctl "set-volume" "-l" "1.4" "@DEFAULT_AUDIO_SINK@" "5%-"];
      mute = [wpctl "set-mute" "@DEFAULT_AUDIO_SINK@" "toggle"];
      play = [playerctl "play-pause"];
      next = [playerctl "next"];
      previous = [playerctl "previous"];
      brighter = [(lib.getExe pkgs.brightnessctl) "set" "5%+"];
      dimmer = [(lib.getExe pkgs.brightnessctl) "set" "5%-"];
      menu = [
        (toString (pkgs.writeShellScript "desktop-menu" ''
          ${qs} ipc call shortcuts toggle ${lib.escapeShellArg (builtins.toJSON {inherit menu;})} || exec ${fallback}
        ''))
      ];
    }
    // lib.optionalAttrs (telegramPackage != null) {telegram = [(lib.getExe telegramPackage)];}
    // lib.optionalAttrs (audioPackage != null) {audio = [(lib.getExe audioPackage)];}
    // lib.optionalAttrs (browserPackage != null) {browser = [browser];};
  item = key: ru: desc: name: {
    inherit key ru desc;
    argv = commands.${name};
  };
  browserName = lib.getName browserPackage;
  entries =
    [
      (item "c" "с" "Control center" "control")
      (item "n" "т" "Notifications" "history")
      (item "v" "м" "Clipboard" "clipboard")
      (item "w" "ц" "Windows" "windows")
    ]
    ++ lib.optional (browserPackage != null)
    (item "f" "а" (lib.toUpper (lib.substring 0 1 browserName) + lib.substring 1 (-1) browserName) "browser")
    ++ lib.optional (commands ? telegram) (item "t" "е" "Telegram" "telegram")
    ++ lib.optionals (browserPackage != null) (map (app: {
        inherit (app) key ru desc;
        argv = [browser app.url];
      })
      webApps)
    ++ lib.optional (commands ? audio) (item "s" "ы" "Audio" "audio");
  keys = lib.concatMap (entry: lib.unique [entry.key entry.ru]) entries;
  menu = assert lib.assertMsg (lib.allUnique keys) "desktop-session.webApps contains a duplicate or reserved menu key"; entries;
  fallback = self.mkWhichKeyExe pkgs (map (entry: {
      inherit (entry) key desc;
      cmd = lib.escapeShellArgs entry.argv;
    })
    menu);
in {
  inherit commands menu;
  clipboardWatcher = pkgs.writeShellApplication {
    name = "clipboard-watcher";
    runtimeInputs = [pkgs.cliphist pkgs.wl-clipboard];
    text = ''
      exec wl-paste --watch cliphist store
    '';
  };
}
