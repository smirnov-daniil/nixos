{self, ...}: {
  perSystem = {
    pkgs,
    lib,
    ...
  }: let
    gru = self.nixosConfigurations.gru;
    default = gru.config;
    variant = compositors: loginManager:
      (gru.extendModules {
        modules = [{desktop-session = {inherit compositors loginManager;};}];
      }).config;
    both = variant ["niri" "umbriel"] "greetd";
    alternative = variant ["umbriel"] "ly";
    niri = default.programs.niri.package;
    sessions = both.services.displayManager.sessionData.desktops;
    toml = alternative.environment.etc."xdg/umbriel/config.toml".source;
  in {
    checks.gru-desktop = assert default.programs.niri.enable && !default.programs.umbriel.enable;
    assert default.services.greetd.enable && !default.services.displayManager.ly.enable;
    assert lib.hasInfix "--kb-sessions 2" both.services.greetd.settings.default_session.command;
    assert both.services.displayManager.defaultSession == "niri";
    assert !alternative.programs.niri.enable && alternative.programs.umbriel.enable;
    assert !alternative.services.greetd.enable && alternative.services.displayManager.ly.enable;
    assert alternative.services.displayManager.defaultSession == "umbriel";
      pkgs.runCommand "gru-desktop" {} ''
        test -f ${sessions}/share/wayland-sessions/niri.desktop
        test -f ${sessions}/share/wayland-sessions/umbriel.desktop
        export HOME="$TMPDIR"
        ${niri}/bin/niri validate
        ${alternative.programs.umbriel.package}/bin/umbriel config validate -c ${toml}
        for key in Mod+D Mod+S Mod+Return Mod+Space XF86AudioMute; do
          grep -Fq "\"$key\"" ${niri}/niri-config.kdl
          grep -Fq "$key" ${toml}
        done
        touch "$out"
      '';
  };
}
