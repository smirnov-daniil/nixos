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
    lock = import ./_session-lock.nix {
      inherit pkgs;
      shell = cfg.quickshellPackage;
    };
    keys = import ../../packages/_desktop-keys.nix {inherit lib;};
    shared = import ../../packages/_desktop-settings.nix {inherit lib pkgs;};
    telegramPackage =
      if config.features.apps.enable or false
      then config.features.apps.packages.telegram
      else null;
    roles = import ../../packages/_desktop-roles.nix {inherit lib;};
    selected = roles.terminal (lib.getExe cfg.terminalPackage) cfg.terminalExecArgs;
    terminal = selected.exe;
    terminalCommand = selected.command;
    primary = builtins.head cfg.compositors;
    useGreetd = cfg.loginManager == "greetd";
    sessions = config.services.displayManager.sessionData.desktops;
    umbriel = config.programs.umbriel.package;
    startSession = {
      niri = "niri-session";
      umbriel = "${umbriel}/bin/start-umbriel";
    };
    blank = toString cfg.idle.blankAfter;
    idle = compositor:
      pkgs.writeShellApplication {
        name = "idle";
        runtimeInputs = [pkgs.swayidle];
        text = ''
          exec swayidle -w \
            timeout ${toString cfg.idle.lockAfter} '${lib.getExe lock}' \
            ${
            if compositor == "niri"
            then "timeout ${blank} '${lib.getExe pkgs.niri} msg action power-off-monitors'"
            else "timeout ${blank} '${umbriel}/bin/umbriel msg dpms-off' resume '${umbriel}/bin/umbriel msg dpms-on'"
          } \
            lock '${lib.getExe lock}' \
            before-sleep '${lib.getExe lock}'
        '';
      };
  in {
    imports = [self.nixosModules.preferences self.nixosModules.browser self.nixosModules.appearance];

    options."desktop-session" = {
      inherit (keys) shortcuts;
      inherit (shared) keyboard terminalExecArgs audioPackage;
      webApps = shared.webApps cfg.browserPackage;
      compositors = lib.mkOption {
        type = lib.types.addCheck (lib.types.nonEmptyListOf (lib.types.enum (builtins.attrNames startSession))) lib.allUnique;
        default = ["niri"];
        description = "Wayland sessions to install, default first.";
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
      terminalPackage = lib.mkOption {
        type = lib.types.package;
        default = self.packages.${pkgs.stdenv.hostPlatform.system}.terminal;
      };
      quickshellPackage = lib.mkOption {
        type = lib.types.package;
        default = pkgs.quickshell;
        apply = package:
          self.packages.${pkgs.stdenv.hostPlatform.system}.quickshellWrapped.override {
            package = package.quickshellBase or package;
            inherit terminalCommand;
            iconTheme = cfg.icons.name;
          };
      };
    };

    config = {
      assertions = [
        {
          assertion = cfg.idle.blankAfter > cfg.idle.lockAfter;
          message = "desktop-session.idle.blankAfter must be greater than lockAfter (seconds).";
        }
      ];
      programs.niri.enable = builtins.elem "niri" cfg.compositors;
      programs.umbriel.enable = builtins.elem "umbriel" cfg.compositors;
      environment.etc."xdg/umbriel/config.toml" = lib.mkIf config.programs.umbriel.enable {
        source = (pkgs.formats.toml {}).generate "umbriel.toml" (import ./_umbriel.nix {
          inherit self pkgs lib;
          inherit terminal telegramPackage;
          inherit (cfg) browserPackage audioPackage webApps keyboard shortcuts;
          quickshell = cfg.quickshellPackage;
          autostart = config.preferences.autostart ++ [(idle "umbriel")];
        });
      };
      programs.niri.package = inputs.wrapper-modules.wrappers.niri.wrap {
        inherit pkgs;
        imports = [self.wrappersModules.niri];
        inherit terminal telegramPackage;
        inherit (cfg) browserPackage audioPackage webApps keyboard shortcuts cursor terminalExecArgs;
        quickshell = cfg.quickshellPackage;
        autostart = config.preferences.autostart ++ config.preferences.niri.autostart ++ [(idle "niri")];
        renderDrmDevice = config.preferences.niri.renderDrmDevice;
        extraBinds = config.preferences.niri.binds;
      };

      security = {
        polkit = {
          enable = true;
          # The setuid pkexec wrapper became opt-in in nixpkgs; without it the
          # only pkexec on PATH is the plain non-setuid binary, exiting 127.
          enablePkexecWrapper = true;
        };
        soteria.enable = true;
      };

      environment.sessionVariables = {
        TERMINAL = terminal;
        FLAKE_TERMINAL_COMMAND = lib.escapeShellArgs terminalCommand;
      };
      environment.systemPackages = [
        cfg.terminalPackage
        cfg.quickshellPackage
      ];

      services = {
        displayManager = {
          defaultSession = primary;
          ly = lib.mkIf (!useGreetd) {
            enable = true;
            x11Support = false;
          };
        };
        greetd = lib.mkIf useGreetd {
          enable = true;
          useTextGreeter = true;
          settings.default_session = {
            command = "${lib.getExe pkgs.tuigreet} --time --remember --kb-sessions 2 --sessions ${sessions}/share/wayland-sessions --cmd ${startSession.${primary}}";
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
