{
  self,
  lib,
  pkgs,
  terminal,
  quickshell,
  umbriel,
  autostart,
}: let
  desktop = import ../../packages/_desktop-actions.nix {
    inherit self pkgs terminal quickshell;
    windowsCommand = "${umbriel}/bin/umbriel msg window-focus-next";
  };
  workspaceBinds = lib.mergeAttrsList (map (i: let
    key = toString (lib.mod i 10);
  in {
    "Mod+${key}" = "workspace-switch ${toString i}";
    "Mod+Shift+${key}" = "window-move-to-workspace ${toString i}";
  }) (lib.range 1 10));
in {
  general.autostart = map (entry:
    if lib.isDerivation entry
    then lib.getExe entry
    else entry)
  ([quickshell desktop.clipboardWatcher] ++ autostart);
  input.keyboard = {
    layout = "us,ru";
    options = "caps:escape";
    repeat_rate = 40;
    repeat_delay = 250;
  };
  keybinds =
    lib.mapAttrs (key: cmd: {
      action = "spawn ${cmd}";
      repeat = lib.hasPrefix "XF86MonBrightness" key || lib.hasSuffix "Volume" key;
    })
    desktop.bindings
    // workspaceBinds
    // {
      "Mod+Space" = "keyboard-layout-next";
      "Mod+Q" = "window-close";
      "Mod+F" = "window-toggle-maximize";
      "Mod+G" = "window-toggle-fullscreen";
      "Mod+Shift+F" = "window-toggle-floating";
      "Mod+H" = "window-focus-left";
      "Mod+L" = "window-focus-right";
      "Mod+J" = "window-focus-down";
      "Mod+K" = "window-focus-up";
      "Mod+Shift+H" = "column-move-left";
      "Mod+Shift+L" = "column-move-right";
      "Mod+Shift+J" = "window-move-down";
      "Mod+Shift+K" = "window-move-up";
      "Mod+Shift+Escape" = "session-quit";
    };
}
