{
  pkgs,
  lib,
  self,
  inputs,
  compositors,
  actions,
  terminalExecArgs,
  keyboard,
  shortcuts,
  cursor,
  autostart,
  niri,
  umbriel,
  idle,
}: let
  desktop = import ./_desktop-actions.nix (actions // {inherit self pkgs;});
  start = {
    niri = "niri-session";
    umbriel = "${umbriel}/bin/start-umbriel";
  };
  names = builtins.attrNames start;
  primary = builtins.head compositors;
in {
  inherit names primary;
  command = start.${primary};
  hasNiri = builtins.elem "niri" compositors;
  hasUmbriel = builtins.elem "umbriel" compositors;
  niriPackage = inputs.wrapper-modules.wrappers.niri.wrap (actions
    // {
      inherit pkgs cursor keyboard shortcuts terminalExecArgs;
      imports = [self.wrappersModules.niri];
      autostart = autostart ++ niri.autostart ++ [idle.niri];
      inherit (niri) renderDrmDevice;
      extraBinds = niri.binds;
    });
  umbrielConfig = (pkgs.formats.toml {}).generate "umbriel.toml" (import ./umbriel/_settings.nix {
    inherit lib keyboard shortcuts;
    inherit (desktop) commands;
    autostart = desktop.startCommands (desktop.startup ++ autostart ++ [idle.umbriel]);
  });
}
