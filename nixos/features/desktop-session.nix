{
  self,
  inputs,
  ...
}: {
  flake.nixosModules.desktop-session = {
    pkgs,
    config,
    lib,
    ...
  }: let
    cfg = config."desktop-session";
    notifications = import ../../packages/_notifications.nix {inherit pkgs lib;};
    lock = import ../../packages/_quickshell-lock.nix {
      inherit pkgs;
      shell = cfg.quickshellPackage;
    };
    keys = import ../../packages/_desktop-keys.nix {
      inherit lib;
      history = !(cfg.quickshellPackage ? notificationDaemon);
    };
    shared = import ../../packages/_desktop-settings.nix {inherit lib pkgs;};
    telegramPackage =
      if config.features.apps.enable or false
      then config.features.apps.packages.telegram
      else null;
    selected =
      if config.desktop.terminal == null
      then throw "A desktop session requires a primary terminal."
      else config.desktop.terminal;
    terminal = selected.exe;
    terminalCommand = selected.command;
    browserPackage = config.desktop.browser;
    useGreetd = cfg.loginManager == "greetd";
    sessions = config.services.displayManager.sessionData.desktops;
    umbriel = config.programs.umbriel.package;
    render = import ../../packages/_desktop-sessions.nix {
      inherit pkgs lib self inputs umbriel;
      inherit (cfg) compositors keyboard shortcuts cursor autostart niri;
      terminalExecArgs = selected.execArgs;
      actions = {
        inherit terminal telegramPackage browserPackage;
        inherit (cfg) webApps audioPackage;
        quickshell = cfg.quickshellPackage;
      };
      idle = lib.genAttrs render.names idle;
    };
    idle = import ../../packages/_desktop-idle.nix {
      inherit pkgs lock umbriel;
      settings = cfg.idle;
    };
  in {
    imports = [self.nixosModules.preferences self.modules.nixos.terminal self.modules.nixos.browser self.nixosModules.appearance];

    options."desktop-session" = {
      inherit (keys) shortcuts;
      inherit (shared) keyboard audioPackage;
      webApps = shared.webApps browserPackage;
      compositors = lib.mkOption {
        type = lib.types.nonEmptyListOf (lib.types.enum render.names);
        apply = sessions: assert lib.assertMsg (lib.allUnique sessions) "desktop-session.compositors must not contain duplicates"; sessions;
        default = ["niri"];
        description = "Wayland sessions to install, default first.";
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

    config = {
      assertions = [
        {
          assertion = cfg.idle.blankAfter > cfg.idle.lockAfter;
          message = "desktop-session.idle.blankAfter must be greater than lockAfter (seconds).";
        }
      ];
      programs.niri = {
        enable = render.hasNiri;
        package = render.niriPackage;
      };
      programs.umbriel.enable = render.hasUmbriel;
      environment.etc."xdg/umbriel/config.toml" = lib.mkIf config.programs.umbriel.enable {
        source = render.umbrielConfig;
      };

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
          defaultSession = render.primary;
          ly = lib.mkIf (!useGreetd) {
            enable = true;
            x11Support = false;
          };
        };
        greetd = lib.mkIf useGreetd {
          enable = true;
          useTextGreeter = true;
          settings.default_session = {
            command = "${lib.getExe pkgs.tuigreet} --time --remember --kb-sessions 2 --sessions ${sessions}/share/wayland-sessions --cmd ${render.command}";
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
