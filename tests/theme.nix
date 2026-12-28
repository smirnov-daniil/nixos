{self, ...}: {
  perSystem = {
    pkgs,
    lib,
    ...
  }: let
    palette = import ../profiles/theme.nix;
    appearance = import ../profiles/appearance.nix;
    original = (import ../theme.nix).flake;
    changed = import ../lib/theme.nix (palette // {base0A = "#01aBcD";});
    bat = import ../packages/bat/_theme.nix {
      inherit lib;
      inherit (changed) theme;
    };
    gru = self.nixosConfigurations.gru.config;
    inherit (gru.desktop-session) cursor icons gtkTheme;
    inherit (gru.fonts.fontconfig) defaultFonts;
    sessionVariables = gru.desktop-session.environment;
    gtk = version: let
      ini = gru.environment.etc."xdg/gtk-${version}.0/settings.ini".text;
    in
      lib.all (line: lib.elem line (lib.splitString "\n" ini)) [
        "gtk-theme-name=${gtkTheme.name}"
        "gtk-icon-theme-name=${icons.name}"
        "gtk-cursor-theme-name=${cursor.name}"
        "gtk-cursor-theme-size=${toString cursor.size}"
      ];
    dconf = database: let
      values = database.settings."org/gnome/desktop/interface" or {};
    in
      values.gtk-theme or null
      == gtkTheme.name
      && values.icon-theme or null == icons.name
      && values.cursor-theme or null == cursor.name
      && values.cursor-size.value or null == cursor.size;
    resourceChecks = lib.filter (check: lib.elem check.name ["desktop-themes" "gtk-theme"]) gru.system.checks;
  in {
    checks.theme = assert original.theme == palette && self.theme == palette;
    assert builtins.length (builtins.attrNames palette) == 16;
    assert !(builtins.tryEval (import ../lib/theme.nix (palette // {base0A = "#fffffg";}))).success;
    assert !(builtins.tryEval (import ../lib/theme.nix (palette // {extra = "#ffffff";}))).success;
    assert builtins.mapAttrs (_: color: "#${color}") original.themeNoHash == palette;
    assert original.themeNoHash == self.themeNoHash;
    assert changed.theme == original.theme // {base0A = "#01aBcD";};
    assert changed.themeNoHash == original.themeNoHash // {base0A = "01aBcD";};
    assert changed.colors.warning == "#01aBcD" && changed.hex.warning == "01aBcD";
    assert changed.rgb changed.roles.warning == "rgb:01aBcD";
    assert changed.ansi
    == (with changed.theme; [
      base00
      base08
      base0B
      base0A
      changed.colors.primary
      base0E
      base0C
      base05
      base03
      base08
      base0B
      base0A
      changed.colors.primary
      base0E
      base0C
      base07
    ]);
    assert defaultFonts.serif == [appearance.fonts.sans] && defaultFonts.sansSerif == defaultFonts.serif;
    assert defaultFonts.monospace == [appearance.fonts.mono];
    assert lib.all (font: lib.elem font gru.fonts.packages) [pkgs.ubuntu-sans pkgs.nerd-fonts.jetbrains-mono];
    assert cursor.name == appearance.cursor.name && cursor.size == appearance.cursor.size;
    assert icons.name == appearance.icons.name && gtkTheme.name == appearance.gtk;
    assert lib.all gtk ["3" "4"] && lib.any dconf gru.programs.dconf.profiles.user.databases;
    assert sessionVariables.XCURSOR_THEME == cursor.name && sessionVariables.XCURSOR_SIZE == toString cursor.size;
    assert !gru.desktop.panel.quickshell.enable || gru.desktop.panel.provider.package.iconTheme == icons.name;
    assert builtins.length resourceChecks == 2;
      pkgs.runCommand "theme" {
        inherit resourceChecks;
        nativeBuildInputs = [pkgs.fontconfig pkgs.python3];
        EXPECTED_PRIMARY = changed.colors.primary;
        EXPECTED_MONO = appearance.fonts.mono;
        QS_FLAKE_THEME_FILE = pkgs.writeText "test-theme.json" (builtins.toJSON (import ../packages/quickshell/_theme.nix changed.theme));
      } ''
        export HOME="$TMPDIR" XDG_RUNTIME_DIR="$TMPDIR/runtime"
        export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software
        mkdir -m700 "$XDG_RUNTIME_DIR" Common
        fc-scan --format '%{family[0]}\n' ${pkgs.ubuntu-sans}/share/fonts > sans
        fc-scan --format '%{family[0]}\n' ${pkgs.nerd-fonts.jetbrains-mono}/share/fonts > mono
        grep -Fx ${lib.escapeShellArg appearance.fonts.sans} sans
        grep -Fx "$EXPECTED_MONO" mono
        python3 - ${pkgs.writeText "alternate.tmTheme" bat} <<'PY'
        import plistlib
        import sys

        with open(sys.argv[1], "rb") as source:
            rules = plistlib.load(source)["settings"]
        warning = [r["settings"]["foreground"] for r in rules if r.get("scope") == "markup.warning"]
        assert warning == ["#01aBcD"], warning
        PY
        cp ${../packages/quickshell/Common/Theme.qml} Common/Theme.qml
        cp ${./theme/shell.qml} shell.qml
        timeout 10 ${pkgs.quickshell}/bin/qs -p "$PWD" >log 2>&1 || { cat log; exit 1; }
        grep -Fq 'theme loaded' log || { cat log; exit 1; }
        touch "$out"
      '';
  };
}
