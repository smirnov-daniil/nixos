{self, ...}: {
  perSystem = {
    pkgs,
    lib,
    ...
  }: let
    inherit (self.theme) base00 base06 base0A base0B base0D;
    themes = (import ../profiles/appearance.nix).icons;
    iconName = name:
      assert lib.assertMsg (builtins.match "[A-Za-z0-9][A-Za-z0-9._-]*" name != null) "Invalid icon theme directory"; name;
    iconThemeName = iconName themes.name;
    fallback = iconName themes.fallback;
    icon = names: color: shape: detail: let
      name = builtins.head names;
    in ''
      cat > "${name}.svg" <<'SVG'
      <svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 16 16" shape-rendering="crispEdges">
        <path fill="${color}" d="${shape}"/>
        <path fill="${base00}" d="${detail}"/>
        <path fill="${base06}" d="M3 2h3v1H3z"/>
      </svg>
      SVG
      ${lib.concatMapStringsSep "\n" (alias: "ln -s ${name}.svg ${alias}.svg") (builtins.tail names)}
    '';
    tile = "M3 1h10v1h1v1h1v10h-1v1h-1v1H3v-1H2v-1H1V3h1V2h1z";
    disc = "M5 1h6v1h2v1h1v2h1v6h-1v2h-1v1h-2v1H5v-1H3v-1H2v-2H1V5h1V3h1V2h2z";
    icons = pkgs.runCommand "gru-retro-icons" {} ''
      test -f ${pkgs.gruvbox-plus-icons}/share/icons/${fallback}/index.theme
      dir="$out/share/icons/${iconThemeName}"
      mkdir -p "$dir/scalable/apps"
      cat > "$dir/index.theme" <<'THEME'
      [Icon Theme]
      Name=Gru Retro
      Inherits=${fallback},hicolor
      Directories=scalable/apps

      [scalable/apps]
      Size=32
      Type=Scalable
      MinSize=16
      MaxSize=256
      Context=Applications
      THEME
      cd "$dir/scalable/apps"
      ${icon ["zen" "zen-browser" "app.zen_browser.zen"] base0A disc "M4 5h8v2h-2v1H9v1H7v1h5v2H4v-2h1V9h2V8h1V7H4z"}
      ${icon ["com.mitchellh.ghostty" "ghostty" "utilities-terminal"] base0B tile "M3 5h2v1h1v1h1v2H6v1H5v1H3V9h2V7H3zM8 10h5v2H8z"}
      ${icon ["org.telegram.desktop" "telegram" "telegram-desktop"] base0D disc "M3 7h2V6h3V5h2V4h3v2h-1v3h-1v3H9v-1H8v-1H7V9h1V8h1V7h1V6H9v1H8v1H6v1H5V8H3z"}
      ${icon ["code" "vscode" "visual-studio-code"] base0D tile "M3 7h1V6h1V5h2v2H6v2h1v2H5v-1H4V9H3zM13 7h-1V6h-1V5H9v2h1v2H9v2h2v-1h1V9h1z"}
      ${icon ["folder" "system-file-manager" "org.gnome.Nautilus" "thunar"] base0A "M2 2h5v1h1v1h6v1h1v8h-1v1H2v-1H1V3h1z" "M2 6h12v1H2zM10 11h3v1h-3z"}
      ${icon ["mpv" "io.mpv.Mpv" "video-x-generic"] base0D tile "M6 4h1v1h2v1h1v1h2v2h-2v1H9v1H7v1H6z"}
      ${icon ["feishin" "Feishin" "audio-x-generic" "folder-music"] base0B disc "M6 5h3V4h3v7h-1v1H9v-2h1V7H8v5H7v1H4v-2h2z"}
      ${icon ["com.obsproject.Studio" "obs"] base0A tile "M6 4h4v1h1v1h1v4h-1v1h-1v1H6v-1H5v-1H4V6h1V5h1z"}
      ${icon ["localsend" "org.localsend.localsend_app"] base0B tile "M3 5h6V4h1v1h1v1h1v1h-1v1H9V7H3zM13 9H7V8H5v1H4v1h1v1h1v1h1v-1h6z"}
      ${icon ["pavucontrol" "org.pulseaudio.pavucontrol" "preferences-system"] base0A tile "M4 4h1v3h1v2H5v3H4V9H3V7h1zM8 4h1v1h1v2H9v5H8V7H7V5h1zM12 4h1v5h1v2h-1v1h-1v-1h-1V9h1z"}
    '';
  in {
    packages.gru-icons = pkgs.buildEnv {
      name = "gru-retro-icon-theme";
      passthru = {inherit iconThemeName;};
      paths = [icons pkgs.gruvbox-plus-icons];
      pathsToLink = ["/share/icons"];
    };
  };
}
