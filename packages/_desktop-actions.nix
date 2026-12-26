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
  inherit (import ./_desktop-keys.nix {inherit lib;}) menuItems;
  browser = (import ./_desktop-roles.nix {inherit lib;}).browser browserPackage;
  ipc = target: [qs "ipc" "call" target "toggle"];
  commands =
    (import ./_screenshots.nix {inherit pkgs;})
    // {
      terminal = [terminal];
      launcher = ipc "launcher";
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
    // lib.optionalAttrs (!(quickshell ? notificationDaemon)) {history = ipc "history";}
    // lib.optionalAttrs (telegramPackage != null) {telegram = [(lib.getExe telegramPackage)];}
    // lib.optionalAttrs (audioPackage != null) {audio = [(lib.getExe audioPackage)];}
    // lib.optionalAttrs (browser != null) {browser = [browser.exe];};
  entries = lib.concatMap (entry:
    if entry ? webApps
    then
      lib.optionals (browser != null) (map (app: {
          inherit (app) key ru desc;
          argv = browser.open app.url;
        })
        webApps)
    else
      lib.optional (commands ? ${entry.name}) {
        inherit (entry.menu) key ru;
        desc =
          if entry.name == "browser"
          then browser.label
          else entry.menu.desc;
        argv = commands.${entry.name};
      })
  menuItems;
  keys = lib.concatMap (entry: lib.unique [entry.key entry.ru]) entries;
  menu = assert lib.assertMsg (lib.allUnique keys) "desktop-session.webApps contains a duplicate or reserved menu key"; entries;
  fallback = self.mkWhichKeyExe pkgs (map (entry: {
      inherit (entry) key desc;
      cmd = lib.escapeShellArgs entry.argv;
    })
    menu);
  clipboardWatcher = pkgs.writeShellApplication {
    name = "clipboard-watcher";
    runtimeInputs = [pkgs.cliphist pkgs.wl-clipboard];
    text = ''
      exec wl-paste --watch cliphist store
    '';
  };
in {
  inherit commands menu;
  startup = lib.optional (quickshell ? notificationDaemon) quickshell.notificationDaemon ++ [quickshell clipboardWatcher];
  startCommands = map (entry:
    if lib.isDerivation entry
    then lib.getExe entry
    else entry);
}
