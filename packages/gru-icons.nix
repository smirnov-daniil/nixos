{self, ...}: {
  perSystem = {
    pkgs,
    lib,
    ...
  }: let
    inherit (self.theme) base06;
    themes = (import ../profiles/appearance.nix).icons;
    iconName = name:
      assert lib.assertMsg (builtins.match "[A-Za-z0-9][A-Za-z0-9._-]*" name != null) "Invalid icon theme directory"; name;
    iconThemeName = iconName themes.name;
    fallback = iconName themes.fallback;
    actions = builtins.fromJSON (builtins.readFile ./quickshell/actions.json);
    icon = name: path: ''
      cat > "${name}.svg" <<'SVG'
      <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 12 12" shape-rendering="crispEdges">
        <path fill="${base06}" fill-rule="evenodd" d="${path}"/>
      </svg>
      SVG
    '';
    icons = pkgs.runCommand "gru-retro-icons" {} ''
      test -f ${pkgs.gruvbox-plus-icons}/share/icons/${fallback}/index.theme
      dir="$out/share/icons/${iconThemeName}"
      mkdir -p "$dir/scalable/actions"
      cat > "$dir/index.theme" <<'THEME'
      [Icon Theme]
      Name=Gru Retro
      Inherits=hicolor,${fallback}
      Directories=scalable/actions

      [scalable/actions]
      Size=32
      Type=Scalable
      MinSize=16
      MaxSize=256
      Context=Actions
      THEME
      cd "$dir/scalable/actions"
      ${lib.concatStringsSep "\n" (lib.mapAttrsToList icon actions)}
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
