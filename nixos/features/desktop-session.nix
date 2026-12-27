{self, ...}: {
  flake.modules.nixos.desktop-session = {
    options,
    pkgs,
    config,
    lib,
    ...
  }: let
    cfg = config."desktop-session";
    notifications = import ../../packages/_notifications.nix {inherit pkgs lib;};
    keys = import ../../packages/_desktop-keys.nix {
      inherit lib;
      history = !(cfg.quickshellPackage ? notificationDaemon);
    };
    shared = import ../../packages/_desktop-settings.nix {inherit lib pkgs;};
    terminalCommand = (import ./_session.nix {inherit config pkgs self;}).terminal.command;
    browserPackage = config.desktop.browser;
    useGreetd = cfg.loginManager == "greetd";
    sessions = config.services.displayManager.sessionData.desktops;
    names = builtins.attrNames cfg.commands;
    primary = config.services.displayManager.defaultSession;
    explicit = options.services.displayManager.defaultSession.highestPrio < (lib.mkDefault null).priority;
    valid = primary != null && lib.elem primary names && (builtins.length names == 1 || explicit);
    command =
      if valid
      then cfg.commands.${primary}
      else "";
  in {
    imports = [self.modules.nixos.terminal self.modules.nixos.browser self.modules.nixos.appearance];

    options.desktop.enable = lib.mkEnableOption "managed Wayland sessions";
    options."desktop-session" = {
      autostart = import ./_session-startup.nix lib;
      inherit (keys) shortcuts;
      inherit (shared) keyboard audioPackage;
      webApps = shared.webApps browserPackage;
      commands = lib.mkOption {
        type = lib.types.attrsOf (lib.types.unique {message = "Session names must be distinct.";} lib.types.nonEmptyStr);
        default = {};
        internal = true;
      };
      notifications = lib.mkOption {
        type = lib.types.enum (builtins.attrNames notifications);
        default = "quickshell";
      };
      idle = {
        lockAfter = lib.mkOption {
          type = lib.types.ints.positive;
          default = 300;
        };
        blankAfter = lib.mkOption {
          type = lib.types.ints.positive;
          default = 600;
        };
      };
      loginManager = lib.mkOption {
        type = lib.types.enum ["greetd" "ly"];
        default = "greetd";
      };
      quickshellPackage = lib.mkOption {
        type = lib.types.package;
        default = pkgs.quickshell;
        apply = package:
          notifications.${cfg.notifications} (self.packages.${pkgs.stdenv.hostPlatform.system}.quickshellWrapped.override {
            package = package.quickshellBase or package;
            inherit terminalCommand;
            iconTheme = cfg.icons.name;
          });
      };
    };

    config = lib.mkIf config.desktop.enable {
      desktop.appearance.enable = true;
      assertions = [
        {
          assertion = valid;
          message = "Enable a Wayland session and explicitly set services.displayManager.defaultSession to an enabled session when several are installed.";
        }
        {
          assertion = cfg.idle.blankAfter > cfg.idle.lockAfter;
          message = "desktop-session.idle.blankAfter must be greater than lockAfter (seconds).";
        }
      ];
      security = {
        polkit = {
          enable = true;
          # The setuid pkexec wrapper became opt-in in nixpkgs; without it the
          # only pkexec on PATH is the plain non-setuid binary, exiting 127.
        };
        soteria.enable = true;
      };

      environment.systemPackages = [cfg.quickshellPackage];

      services = {
        displayManager = {
          defaultSession = lib.mkIf (builtins.length names == 1) (lib.mkDefault (builtins.head names));
          ly = lib.mkIf (!useGreetd) {
            enable = true;
            x11Support = false;
          };
        };
        greetd = lib.mkIf useGreetd {
          enable = true;
          useTextGreeter = true;
          settings.default_session = {
            command = "${lib.getExe pkgs.tuigreet} --time --remember --kb-sessions 2 --sessions ${sessions}/share/wayland-sessions --cmd ${command}";
            user = "greeter";
          };
        };
        upower.enable = true;
        power-profiles-daemon.enable = true;
      };

      systemd.tmpfiles.rules = lib.optional useGreetd "d /var/cache/tuigreet 0755 greeter greeter -";
    };
  };
}
