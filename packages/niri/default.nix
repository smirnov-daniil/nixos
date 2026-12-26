{
  inputs,
  lib,
  self,
  ...
}: {
  flake.wrappersModules.niri = {
    config,
    lib,
    pkgs,
    ...
  }: let
    selfpkgs = self.packages.${config.pkgs.stdenv.hostPlatform.system};
    roles = import ../_desktop-roles.nix {inherit lib;};
    defaults = roles.select {
      inherit pkgs;
      packages = selfpkgs;
    } {};
    terminal = roles.terminal config.terminal config.terminalExecArgs;
    keys = import ../_desktop-keys.nix {
      inherit lib;
      history = !(config.quickshell ? notificationDaemon);
    };
    shared = import ../_desktop-settings.nix {inherit lib pkgs;};
    desktop = import ../_desktop-actions.nix {
      inherit self pkgs;
      inherit (config) terminal quickshell browserPackage webApps telegramPackage audioPackage;
    };
  in {
    options = {
      inherit (keys) shortcuts;
      inherit (shared) cursor keyboard terminalExecArgs audioPackage;
      webApps = shared.webApps config.browserPackage;
      telegramPackage = shared.apps.telegram;
      extraBinds = lib.mkOption {
        type = lib.types.attrsOf lib.types.anything;
        default = {};
      };
      terminal = lib.mkOption {
        type = lib.types.nonEmptyStr;
        default = lib.getExe selfpkgs.terminal;
      };
      browserPackage = lib.mkOption {
        type = lib.types.nullOr lib.types.package;
        default = defaults.browserPackage;
      };
      quickshell = lib.mkOption {
        type = lib.types.package;
        default = selfpkgs.quickshellWrapped.override {
          terminalCommand = terminal.command;
        };
      };
    };
    options.autostart = lib.mkOption {
      type = lib.types.listOf (lib.types.either lib.types.str lib.types.package);
      default = [];
      description = "Extra commands/packages to spawn at niri startup.";
    };
    options.renderDrmDevice = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
    };
    config = {
      # The quickshell bar/launcher/notifications are part of the desktop.
      autostart = desktop.startup;

      settings = import ./_settings.nix {
        inherit lib;
        inherit (config) cursor keyboard shortcuts extraBinds renderDrmDevice;
        autostart = desktop.startCommands config.autostart;
        inherit (desktop) commands;
        activeColor = "#${self.themeNoHash.base09}";
        xwaylandSatellite = lib.getExe config.pkgs.xwayland-satellite;
      };
    };
  };

  perSystem = {
    pkgs,
    self',
    ...
  }: {
    # My whole desktop in one package: niri wired to my terminal and editor
    packages.desktop = inputs.wrapper-modules.wrappers.niri.wrap {
      inherit pkgs;
      imports = [self.wrappersModules.niri];
      terminal = lib.getExe self'.packages.terminal;
      env = {
        EDITOR = lib.getExe ((import ../environment/_editors.nix).default self'.packages);
      };
    };

    packages.niri = inputs.wrapper-modules.wrappers.niri.wrap {
      inherit pkgs;
      imports = [self.wrappersModules.niri];
    };
  };
}
