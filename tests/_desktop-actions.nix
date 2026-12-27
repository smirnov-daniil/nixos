{
  inputs,
  self,
  system,
  lib,
  pkgs,
  variant,
  primary,
  both,
  alternative,
}: let
  packages = self.packages.${system};
  selected = variant {
    features.display-mirror.shortcut = null;
    desktop.ghostty.package = pkgs.foot;
    desktop.zen = {
      primary = true;
      package = pkgs.chromium;
    };
    programs.umbriel.enable = true;
    services.displayManager.defaultSession = "niri";
    desktop-session = {
      shortcuts = {
        history = [];
        menu = "Mod+P";
        browser = "Mod+B";
      };
    };
  };
  external = variant {
    features.display-mirror.enable = lib.mkForce false;
    desktop.ghostty.primary = false;
    desktop.foot.primary = true;
    desktop.panel.quickshell.install = false;
    programs.umbriel.enable = true;
    services.displayManager.defaultSession = "niri";
    desktop.notifications.mako.enable = true;
    desktop-session = {
      idle = {
        lockAfter = 41;
        blankAfter = 81;
      };
    };
    desktop.panel.quickshell = {
      package = packages.quickshellWrapped;
    };
  };
  separate = variant {
    desktop = {
      ghostty.enable = false;
      foot.enable = true;
      zen = {
        primary = true;
        enable = false;
      };
      chromium.enable = true;
    };
  };
  panel = external.desktop.panel.provider.package;
  badIdle = variant {
    desktop-session.idle = {
      lockAfter = 10;
      blankAfter = 10;
    };
  };
  keys = import ../packages/_desktop-keys.nix {inherit lib;};
  shared = import ../packages/_desktop-settings.nix {inherit lib pkgs;};
  defaults =
    (lib.evalModules {
      modules = [
        {
          options = {
            inherit (shared) cursor keyboard terminalExecArgs;
            inherit (keys) shortcuts;
          };
        }
      ];
    }).config;
  common = {
    inherit pkgs self;
    inherit (defaults) keyboard shortcuts;
    actions = {
      terminal = lib.getExe pkgs.foot;
      panel = import ../packages/_quickshell-panel.nix {
        inherit pkgs;
        shell = packages.quickshellWrapped;
      };
      browserPackage = null;
      telegramPackage = null;
      audioPackage = null;
      webApps = [];
    };
    autostart = [pkgs.hello];
  };
  validServer = notifications: notificationServer: let
    session = inputs.wrapper-modules.wrappers.niri.wrap {
      inherit pkgs notificationServer;
      imports = [self.wrappersModules.niri];
      panel = {
        inherit notifications;
        package = pkgs.waybar;
        lock = pkgs.swaylock;
      };
    };
  in
    (builtins.tryEval session.drvPath).success;
  standalone.niriPackage = import ../packages/niri/_session.nix (common
    // {
      inherit inputs;
      inherit (defaults) cursor terminalExecArgs;
      idle = "niri-idle";
      niri = {
        autostart = ["niri-only"];
        renderDrmDevice = null;
        binds = {};
      };
    });
  standalone.umbrielConfig = import ../packages/umbriel/_session.nix (common // {idle = "umbriel-idle";});
  invalid = compositor: overrides:
    !(builtins.tryEval (keys.bind ({
        inherit compositor;
        modifier = "Super";
        shortcuts = {scrollDown = ["Mod+Ctrl+WheelScrollDown"];};
        commands = {};
      }
      // overrides))).success;
  conflicts = compositor:
    invalid compositor {extra."Control+Win+WheelDown" = {};}
    && invalid compositor {extra."logo+CTRL+wheelscrolldown" = {};}
    && invalid compositor {
      modifier = "Alt";
      extra."alt+Control+WheelDown" = {};
    }
    && invalid compositor {extra."Mod+Super+Q" = {};}
    && invalid compositor {shortcuts.left = ["Control+Ctrl+L"];}
    && invalid compositor {shortcuts.left = ["Mod+L" "Win+l"];}
    && invalid compositor {shortcuts.audio = ["Mod+A"];};
  toml = cfg: cfg.environment.etc."xdg/umbriel/config.toml".source;
  niri = cfg: "${cfg.programs.niri.package}/niri-config.kdl";
  terminal = lib.getExe pkgs.foot;
  browser = lib.getExe pkgs.chromium;
in
  assert lib.any (check: !check.assertion && lib.hasPrefix "desktop-session.idle." check.message) badIdle.assertions;
  assert validServer false pkgs.mako;
  assert !(validServer false null);
  assert !(validServer true pkgs.mako);
  assert primary.desktop.panel.provider.notifications;
  assert primary.desktop.notifications.external == null;
  assert primary.desktop-session.shortcuts.history == ["Mod+N"];
  assert lib.elem primary.desktop.panel.provider.package primary.environment.systemPackages;
  assert !(lib.elem panel external.environment.systemPackages);
  assert panel.quickshellBase == pkgs.quickshell;
  assert external.desktop-session.shortcuts.history == [];
  assert separate.environment.sessionVariables.TERMINAL == lib.getExe packages.ghostty;
  assert separate.environment.sessionVariables.BROWSER == lib.getExe packages.zen-browser-plain;
  assert lib.all (pkg: lib.elem pkg separate.environment.systemPackages) [pkgs.foot pkgs.chromium];
  assert !lib.any (pkg: lib.elem pkg separate.environment.systemPackages) [packages.ghostty packages.zen-browser-plain];
  assert primary.desktop.terminal.package == packages.ghostty;
  assert primary.desktop.browser == packages.zen-browser-plain;
  assert lib.all (pkg: lib.elem pkg primary.environment.systemPackages) [packages.ghostty packages.zen-browser-plain];
  assert primary.desktop-session.keyboard
  == {
    layout = "us,ru";
    options = "caps:escape";
    modifier = "Super";
    repeatRate = 40;
    repeatDelay = 250;
  };
  assert keys.workspaceNames == ["w0" "w1" "w2" "w3" "w4" "w5" "w6" "w7" "w8" "w9"];
  assert selected.environment.sessionVariables.TERMINAL == terminal;
  assert selected.environment.sessionVariables.BROWSER == browser;
  assert selected.desktop.browser == pkgs.chromium;
  assert lib.all (pkg: lib.elem pkg selected.environment.systemPackages) [pkgs.foot pkgs.chromium];
  assert !lib.any (pkg: lib.elem pkg selected.environment.systemPackages) [packages.ghostty packages.zen-browser-plain];
  assert alternative.desktop-session.webApps == [];
  assert !lib.elem packages.zen-browser-plain alternative.environment.systemPackages;
  assert lib.all conflicts ["niri" "umbriel"];
    pkgs.runCommand "desktop-actions" {
      nativeBuildInputs = [(pkgs.python3.withPackages (ps: [ps.pyyaml]))];
      inherit terminal browser;
      terminalCommand = both.environment.sessionVariables.FLAKE_TERMINAL_COMMAND;
      actions = both.desktop.panel.provider.package.actionsFile;
    } ''
      export HOME="$TMPDIR"
      kdl=${standalone.niriPackage}/niri-config.kdl
      toml=${standalone.umbrielConfig}
      ${standalone.niriPackage}/bin/niri validate
      ${pkgs.umbriel}/bin/umbriel config validate -c "$toml"
      for file in "$kdl" "$toml"; do
        grep -Fq '${lib.getExe pkgs.hello}' "$file"
      done
      grep -Fq niri-only "$kdl"
      grep -Fq niri-idle "$kdl"
      grep -Fq umbriel-idle "$toml"
      if grep -Eq 'niri-only|niri-idle' "$toml" || grep -Fq umbriel-idle "$kdl"; then exit 1; fi
      ${selected.programs.niri.package}/bin/niri validate
      ${selected.programs.umbriel.package}/bin/umbriel config validate -c ${toml selected}
      ${external.programs.niri.package}/bin/niri validate
      ${external.programs.umbriel.package}/bin/umbriel config validate -c ${toml external}
      test ${panel}/bin/qs -ef ${panel}/bin/quickshell
      grep -Fq '${panel.configDir}' ${panel}/bin/quickshell
      test ! -e ${panel.configDir}/Services/Notifs.qml
      test ! -e ${panel.configDir}/Modules/Notifications/History.qml
      test ! -e ${panel.configDir}/Modules/Notifications/Popups.qml
      grep -Fq 'BatteryAlerts {}' ${panel.configDir}/shell.qml
      if grep -Eq 'Notifs|notificationHistory|History |"history"|Popups ' ${panel.configDir}/{shell.qml,Modules/Bar/Bar.qml}; then exit 1; fi
      python3 ${./packages/desktop_actions.py} ${niri both} ${toml both} ${niri selected} ${toml selected} \
        ${niri external} ${toml external} ${lib.getExe external.desktop.notifications.external}
      touch "$out"
    ''
