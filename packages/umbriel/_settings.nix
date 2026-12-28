{
  lib,
  cursor,
  keyboard,
  shortcuts,
  commands,
  autostart,
}: let
  keys = import ../_desktop-keys.nix {inherit lib;};
in {
  general.mod_key = keyboard.modifier;
  general.autostart = autostart;
  input.cursor = {
    theme = cursor.name;
    inherit (cursor) size;
  };
  input.keyboard = {
    inherit (keyboard) layout options;
    repeat_rate = keyboard.repeatRate;
    repeat_delay = keyboard.repeatDelay;
  };
  keybinds = keys.bind {
    compositor = "umbriel";
    inherit shortcuts commands;
    inherit (keyboard) modifier;
  };
}
