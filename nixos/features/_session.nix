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
  panel =
    if config.desktop.panel.provider == null
    then throw "A desktop session requires a panel."
    else config.desktop.panel.provider;
in {
  inherit terminal;
  environment = builtins.mapAttrs (_: builtins.replaceStrings ["%"] ["%%"]) cfg.environment;
  common = {
    inherit pkgs self;
    inherit (cfg) cursor keyboard shortcuts autostart;
    actions = {
      terminal = terminal.exe;
      browserPackage = config.desktop.browser;
      telegramPackage =
        if config.features.apps.enable or false
        then config.features.apps.packages.telegram
        else null;
      inherit (cfg) webApps audioPackage;
      inherit panel;
      notificationServer = config.desktop.notifications.external;
    };
  };
  idle = import ../../packages/_desktop-idle.nix {
    inherit pkgs;
    inherit (panel) lock;
    settings = cfg.idle;
  };
}
