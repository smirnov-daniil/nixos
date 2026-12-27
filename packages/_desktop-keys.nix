{
  lib,
  panelCommands ? null,
}: let
  command = name: keys: {inherit name keys;};
  panelAction = entry:
    entry
    // {
      panel = true;
      keys = lib.optionals (panelCommands == null || panelCommands ? ${entry.name}) entry.keys;
    };
  repeating = name: key: (command name [key]) // {repeat = true;};
  item = name: keys: key: ru: desc: (command name keys) // {menu = {inherit key ru desc;};};
  common = [
    (command "terminal" ["Mod+Return"])
    (command "menu" ["Mod+D"])
    (panelAction (command "launcher" ["Mod+S"]))
    (panelAction (command "session" ["Mod+Escape"]))
    (command "microphone" ["Mod+Ctrl+V" "XF86AudioMicMute"])
    (command "screen" ["Mod+Ctrl+S"])
    (command "annotate" ["Mod+Shift+E"])
    (command "region" ["Mod+Shift+S"])
    (repeating "louder" "XF86AudioRaiseVolume")
    (repeating "quieter" "XF86AudioLowerVolume")
    (command "mute" ["XF86AudioMute"])
    (command "play" ["XF86AudioPlay" "XF86AudioPause"])
    (command "next" ["XF86AudioNext"])
    (command "previous" ["XF86AudioPrev"])
    (repeating "brighter" "XF86MonBrightnessUp")
    (repeating "dimmer" "XF86MonBrightnessDown")
    (panelAction (item "control" [] "c" "с" "Control center"))
    (panelAction (item "history" ["Mod+N"] "n" "т" "Notifications"))
    (panelAction (item "clipboard" ["Mod+V"] "v" "м" "Clipboard"))
    (panelAction (item "windows" ["Mod+Tab"] "w" "ц" "Windows"))
    (item "browser" [] "f" "а" null)
    (item "telegram" [] "t" "е" "Telegram")
    {webApps = true;}
    (item "audio" [] "s" "ы" "Audio")
  ];
  action = keys: niri: umbriel: {inherit keys niri umbriel;};

  # Named workspaces w0..w9, reachable with Mod+1..Mod+0.
  workspaceNames = map (i: "w${toString i}") (lib.range 0 9);
  workspaces = lib.mergeAttrsList (lib.imap1 (i: name: let
      key = toString (lib.mod i 10);
    in {
      "workspace${toString i}" = action ["Mod+${key}"] {focus-workspace = name;} "workspace-switch ${toString i}";
      "moveToWorkspace${toString i}" = action ["Mod+Shift+${key}"] {move-column-to-workspace = name;} "column-move-to-workspace ${toString i}";
    })
    workspaceNames);
  native =
    workspaces
    // {
      close = action ["Mod+Q"] {close-window = {};} "window-close";
      maximize = action ["Mod+F"] {maximize-column = {};} "window-toggle-maximize";
      fullscreen = action ["Mod+G"] {fullscreen-window = {};} "window-toggle-fullscreen";
      floating = action ["Mod+Shift+F"] {toggle-window-floating = {};} "window-toggle-floating";
      layout = action ["Mod+Space"] {switch-layout = "next";} "keyboard-layout-next";
      left = action ["Mod+H" "Mod+Left"] {focus-column-left = {};} "window-focus-left";
      right = action ["Mod+L" "Mod+Right"] {focus-column-right = {};} "window-focus-right";
      up = action ["Mod+K" "Mod+Up"] {focus-window-up = {};} "window-focus-up";
      down = action ["Mod+J" "Mod+Down"] {focus-window-down = {};} "window-focus-down";
      moveLeft = action ["Mod+Shift+H"] {move-column-left = {};} "column-move-left";
      moveRight = action ["Mod+Shift+L"] {move-column-right = {};} "column-move-right";
      moveUp = action ["Mod+Shift+K"] {move-window-up = {};} "window-move-up";
      moveDown = action ["Mod+Shift+J"] {move-window-down = {};} "window-move-down";
      overview = action ["Mod+O"] {toggle-overview = {};} "overview-toggle";
      center = action ["Mod+C"] {center-column = {};} "column-center";
      narrower = action ["Mod+Ctrl+H"] {set-column-width = "-5%";} "window-modify-primary-extent -0.05";
      wider = action ["Mod+Ctrl+L"] {set-column-width = "+5%";} "window-modify-primary-extent 0.05";
      shorter = action ["Mod+Ctrl+J"] {set-window-height = "-5%";} "window-modify-secondary-extent -0.05";
      taller = action ["Mod+Ctrl+K"] {set-window-height = "+5%";} "window-modify-secondary-extent 0.05";
      scrollLeft = action ["Mod+WheelScrollDown"] {focus-column-left = {};} "window-focus-left";
      scrollRight = action ["Mod+WheelScrollUp"] {focus-column-right = {};} "window-focus-right";
      scrollDown = action ["Mod+Ctrl+WheelScrollDown"] {focus-workspace-down = {};} "workspace-next";
      scrollUp = action ["Mod+Ctrl+WheelScrollUp"] {focus-workspace-up = {};} "workspace-previous";
      quit = action ["Mod+Shift+Escape"] null "session-quit";
    };
  byName = builtins.listToAttrs (map (entry: lib.nameValuePair entry.name entry) (lib.filter (entry: entry ? keys) common));
  defaults = lib.mapAttrs (_: entry: entry.keys) (byName // native);
  keyType = lib.types.strMatching "[a-zA-Z0-9_]+([+][a-zA-Z0-9_]+)*";
  canonical = modifier: key: let
    aliases = {
      mod = lib.toLower modifier;
      win = "super";
      logo = "super";
      control = "ctrl";
    };
    parts = lib.splitString "+" (lib.toLower key);
    normalize = part: aliases.${part} or (lib.replaceStrings ["wheelscroll"] ["wheel"] part);
    normalized = map normalize parts;
  in
    assert lib.assertMsg (lib.allUnique normalized) "Repeated modifier in desktop shortcut: ${key}";
      lib.concatStringsSep "+" (lib.sort builtins.lessThan normalized);
in {
  inherit workspaceNames;
  panelActions = builtins.attrNames (lib.filterAttrs (_: entry: entry.panel or false) byName);
  mirror.niri = "Mod+P";
  menuItems = lib.filter (entry: entry ? menu || entry ? webApps) common;
  shortcuts = lib.mkOption {
    type = lib.types.submodule {
      options = lib.mapAttrs (_: keys:
        lib.mkOption {
          type = lib.types.coercedTo keyType lib.singleton (lib.types.listOf keyType);
          default = keys;
        })
      defaults;
    };
    default = {};
  };
  bind = {
    compositor,
    modifier,
    shortcuts,
    commands,
    extra ? {},
  }: let
    entries =
      lib.concatLists (lib.mapAttrsToList (name: keys: let
        value =
          if native ? ${name}
          then native.${name}.${compositor}
          else if !(commands ? ${name})
          then throw "desktop-session.shortcuts.${name} requires the associated application"
          else if compositor == "niri"
          then {spawn = commands.${name};}
          else {
            action = "spawn ${lib.escapeShellArgs commands.${name}}";
            repeat = byName.${name}.repeat or false;
          };
      in
        lib.optionals (keys != [] && value != null) (map (key: {
            inherit name value;
            key =
              if compositor == "umbriel"
              then lib.replaceStrings ["WheelScroll"] ["Wheel"] key
              else key;
          })
          keys))
      shortcuts)
      ++ lib.mapAttrsToList (key: value: {
        inherit key value;
        name = "preferences.${compositor}.binds";
      })
      extra;
    groups = lib.groupBy (entry: canonical modifier entry.key) entries;
    collisions = lib.filterAttrs (_: group: lib.length group > 1) groups;
    problem = lib.concatStringsSep ", " (lib.mapAttrsToList (key: group: "${key} (${lib.concatMapStringsSep ", " (e: e.name) group})") collisions);
  in
    assert lib.assertMsg (collisions == {}) "Conflicting desktop-session shortcuts for ${compositor}: ${problem}";
      builtins.listToAttrs (map (entry: lib.nameValuePair entry.key entry.value) entries);
}
