{
  inputs,
  self,
  ...
}: {
  perSystem = {
    pkgs,
    lib,
    self',
    ...
  }: {
    packages.quickshellWrapped = lib.makeOverridable ({
      terminalCommand ? [(lib.getExe self'.packages.terminal) "-e"],
      package ? pkgs.quickshell,
      iconTheme ? self'.packages.gru-icons.iconThemeName,
    }: let
      inherit (import ../_screenshots.nix {inherit pkgs;}) screen region;
      configDir = "${./.}";
      actionsFile = pkgs.writeText "quickshell-actions.json" (builtins.toJSON {inherit terminalCommand screen region;});
      wrapped = inputs.wrappers.lib.wrapPackage {
        inherit pkgs package;
        runtimeInputs = [
          pkgs.brightnessctl # OSD + control center brightness slider
          pkgs.cliphist
          pkgs.gammastep
          pkgs.libnotify # notify-send for battery alerts (loops back into the shell)
          pkgs.networkmanager # nmcli for the wifi service
          pkgs.systemd
          pkgs.wf-recorder
          pkgs.wl-clipboard
        ];
        env = {
          "QS_ICON_THEME" = iconTheme;
          "QS_FLAKE_ACTIONS_FILE" = actionsFile;
          # theme.nix is the single source of truth; Common/Theme.qml loads this.
          "QS_FLAKE_THEME_FILE" = pkgs.writeText "quickshell-theme.json" (builtins.toJSON self.theme);
          # Qt 6 blocks XHR on file:// by default; Theme.qml needs it.
          "QML_XHR_ALLOW_FILE_READ" = "1";
        };
        flags."-p" = configDir;
      };
    in
      # Repoint bin/qs at the wrapped entrypoint — wrapPackage only wraps the
      # main binary, and an unwrapped `qs` (no -p, no env) is a footgun.
      pkgs.symlinkJoin {
        passthru = {
          inherit actionsFile iconTheme;
          quickshellBase = package;
        };
        name = "quickshell-wrapped";
        paths = [wrapped];
        postBuild = ''
          rm $out/bin/qs
          ln -s $out/bin/quickshell $out/bin/qs
        '';
        meta = (wrapped.meta or {}) // {mainProgram = "quickshell";};
      }) {};
  };
}
