{
  self,
  lib,
  pkgs,
  terminal,
  quickshell,
  umbriel,
  autostart,
  browserPackage,
  webApps,
  shortcuts,
  keyboard,
}: let
  keys = import ../../packages/_desktop-keys.nix {inherit lib;};
  desktop = import ../../packages/_desktop-actions.nix {
    inherit self pkgs terminal quickshell browserPackage webApps;
    windowsCommand = [(lib.getExe umbriel) "msg" "window-focus-next"];
  };
in {
  general.autostart = map (entry:
    if lib.isDerivation entry
    then lib.getExe entry
    else entry)
  ([quickshell desktop.clipboardWatcher] ++ autostart);
  input.keyboard = {
    inherit (keyboard) layout options;
    repeat_rate = keyboard.repeatRate;
    repeat_delay = keyboard.repeatDelay;
  };
  keybinds = keys.bind {
    compositor = "umbriel";
    inherit shortcuts;
    inherit (desktop) commands;
  };
}
