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
    roles = import ./_desktop-roles.nix {inherit lib;};
    defaults = roles.select {
      inherit pkgs;
      packages = selfpkgs;
    } {};
    terminal = roles.terminal config.terminal config.terminalExecArgs;
    keys = import ./_desktop-keys.nix {inherit lib;};
    shared = import ./_desktop-settings.nix {inherit lib pkgs;};
    desktop = import ./_desktop-actions.nix {
      inherit self pkgs;
      inherit (config) terminal quickshell browserPackage webApps telegramPackage audioPackage;
    };
    inherit (keys) workspaceNames;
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
      autostart = [config.quickshell desktop.clipboardWatcher];

      settings = {
        prefer-no-csd = {};

        # Was a home-manager leftover in ~/.local/share/icons; the theme now
        # comes from the flake (vanilla-dmz in nixos/features/gtk.nix).
        cursor = {
          xcursor-theme = config.cursor.name;
          xcursor-size = config.cursor.size;
        };
        debug = lib.mkIf (config.renderDrmDevice != null) {
          render-drm-device = config.renderDrmDevice;
        };

        input = {
          mod-key = config.keyboard.modifier;
          mod-key-nested = config.keyboard.modifier;
          focus-follows-mouse = {};

          keyboard = {
            xkb = {
              layout = config.keyboard.layout;
              # Layout switching is a niri bind (Mod+Space below), not an xkb option: an
              # xkb toggle still forwards the space to the focused window.
              options = config.keyboard.options;
            };
            repeat-rate = config.keyboard.repeatRate;
            repeat-delay = config.keyboard.repeatDelay;
          };

          touchpad = {
            natural-scroll = {};
            tap = {};
          };

          mouse = {
            accel-profile = "flat";
          };
        };

        binds = keys.bind {
          compositor = "niri";
          inherit (config) shortcuts;
          inherit (config.keyboard) modifier;
          inherit (desktop) commands;
          extra = config.extraBinds;
        };

        layout = {
          gaps = 5;

          focus-ring = {
            width = 2;
            active-color = "#${self.themeNoHash.base09}";
          };
        };

        workspaces = lib.genAttrs workspaceNames (_: {layout.gaps = 5;});

        # wl-mirror fullscreens itself on the external output; keep keyboard
        # focus on the screen being mirrored.
        window-rules = [
          {
            matches = [{app-id = "^at\\.yrlf\\.wl_mirror$";}];
            open-focused = false;
          }
        ];

        xwayland-satellite.path =
          lib.getExe config.pkgs.xwayland-satellite;

        spawn-at-startup = map (entry:
          if lib.isDerivation entry
          then lib.getExe entry
          else entry)
        config.autostart;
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
        EDITOR = lib.getExe ((import ./environment/_editors.nix).default self'.packages);
      };
    };

    packages.niri = inputs.wrapper-modules.wrappers.niri.wrap {
      inherit pkgs;
      imports = [self.wrappersModules.niri];
    };
  };
}
