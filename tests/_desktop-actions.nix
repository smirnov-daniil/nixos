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
  roles = import ../packages/_desktop-roles.nix {inherit lib;};
  select = roles.select {inherit packages pkgs;};
  rejected = role: !(builtins.tryEval (select role)).success;
  selected = variant {
    features.display-mirror.shortcut = null;
    desktop-session =
      select {
        terminal = "foot";
        browser = "chromium";
      }
      // {
        compositors = ["niri" "umbriel"];
        shortcuts = {
          history = [];
          menu = "Mod+P";
          browser = "Mod+B";
        };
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
  standalone = import ../packages/_desktop-sessions.nix {
    inherit inputs lib pkgs self;
    inherit (defaults) cursor keyboard shortcuts terminalExecArgs;
    compositors = ["umbriel" "niri"];
    actions = {
      terminal = lib.getExe pkgs.foot;
      quickshell = packages.quickshellWrapped;
      browserPackage = null;
      telegramPackage = null;
      audioPackage = null;
      webApps = [];
    };
    autostart = [pkgs.hello];
    niri = {
      autostart = ["niri-only"];
      renderDrmDevice = null;
      binds = {};
    };
    inherit (pkgs) umbriel;
    idle = {
      niri = "niri-idle";
      umbriel = "umbriel-idle";
    };
  };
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
  assert primary.desktop-session.terminalPackage == packages.ghostty;
  assert primary.desktop-session.browserPackage == packages.zen-browser-plain;
  assert primary.desktop-session.keyboard
  == {
    layout = "us,ru";
    options = "caps:escape";
    modifier = "Super";
    repeatRate = 40;
    repeatDelay = 250;
  };
  assert keys.workspaceNames == ["w0" "w1" "w2" "w3" "w4" "w5" "w6" "w7" "w8" "w9"];
  assert rejected {terminal = "chromium";} && rejected {terminal = null;};
  assert rejected {browser = "foot";} && rejected {browser = false;};
  assert (select {browser = null;}).browserPackage == null;
  assert selected.environment.sessionVariables.TERMINAL == terminal;
  assert selected.environment.sessionVariables.BROWSER == browser;
  assert selected.programs.zen-browser.package == pkgs.chromium;
  assert lib.all (pkg: lib.elem pkg selected.environment.systemPackages) [pkgs.foot pkgs.chromium];
  assert !lib.any (pkg: lib.elem pkg selected.environment.systemPackages) [packages.ghostty packages.zen-browser-plain];
  assert alternative.desktop-session.webApps == [];
  assert !lib.elem packages.zen-browser-plain alternative.environment.systemPackages;
  assert standalone.primary == "umbriel" && standalone.hasUmbriel && standalone.hasNiri;
  assert standalone.command == "${pkgs.umbriel}/bin/start-umbriel";
  assert lib.all conflicts ["niri" "umbriel"];
    pkgs.runCommand "desktop-actions" {
      nativeBuildInputs = [(pkgs.python3.withPackages (ps: [ps.pyyaml]))];
      inherit terminal browser;
      terminalCommand = both.environment.sessionVariables.FLAKE_TERMINAL_COMMAND;
      actions = both.desktop-session.quickshellPackage.actionsFile;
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
      python3 ${./packages/desktop_actions.py} ${niri both} ${toml both} ${niri selected} ${toml selected}
      touch "$out"
    ''
