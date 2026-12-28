{
  pkgs,
  self,
  actions,
  cursor,
  keyboard,
  shortcuts,
  autostart,
  idle,
}: let
  desktop = import ../_desktop-actions.nix (actions // {inherit self pkgs;});
in
  (pkgs.formats.toml {}).generate "umbriel.toml" (import ./_settings.nix {
    inherit (pkgs) lib;
    inherit cursor keyboard shortcuts;
    inherit (desktop) commands;
    autostart = desktop.startCommands (desktop.startup ++ autostart ++ [idle]);
  })
