{
  config,
  pkgs,
  self,
}: let
  cfg = config.desktop-session;
  terminal =
    if config.desktop.terminal == null
    then throw "A desktop session requires a primary terminal."
    else config.desktop.terminal;
  lock = import ../../packages/_quickshell-lock.nix {
    inherit pkgs;
    shell = cfg.quickshellPackage;
  };
in {
  inherit terminal;
  common = {
    inherit pkgs self;
    inherit (cfg) keyboard shortcuts autostart;
    actions = {
      terminal = terminal.exe;
      browserPackage = config.desktop.browser;
      telegramPackage =
        if config.features.apps.enable or false
        then config.features.apps.packages.telegram
        else null;
      inherit (cfg) webApps audioPackage;
      quickshell = cfg.quickshellPackage;
    };
  };
  idle = import ../../packages/_desktop-idle.nix {
    inherit pkgs lock;
    settings = cfg.idle;
  };
}
