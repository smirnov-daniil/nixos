{
  pkgs,
  package ? pkgs.niri,
  self,
  inputs,
  actions,
  terminalExecArgs,
  keyboard,
  shortcuts,
  cursor,
  autostart,
  niri,
  idle,
}:
inputs.wrapper-modules.wrappers.niri.wrap (actions
  // {
    inherit pkgs package cursor keyboard shortcuts terminalExecArgs;
    imports = [self.wrappersModules.niri];
    autostart = autostart ++ niri.autostart ++ [idle];
    inherit (niri) renderDrmDevice;
    extraBinds = niri.binds;
  })
