theme: let
  keys = builtins.attrNames theme;
  valid = key:
    builtins.match "base0[0-9A-F]" key
    != null
    && builtins.isString theme.${key}
    && builtins.match "#[0-9A-Fa-f]{6}" theme.${key} != null;
  themeNoHash = builtins.mapAttrs (_: builtins.substring 1 6) theme;
  roles = {
    background = "base00";
    surface = "base01";
    selection = "base02";
    muted = "base03";
    text = "base05";
    error = "base08";
    warning = "base0A";
    success = "base0B";
    accent = "base0C";
    primary = "base0D";
  };
  normal = [roles.error roles.success roles.warning roles.primary "base0E" roles.accent];
  slots = [roles.background] ++ normal ++ [roles.text roles.muted] ++ normal ++ ["base07"];
in
  assert builtins.length keys == 16 && builtins.all valid keys; {
    inherit theme themeNoHash roles;
    colors = builtins.mapAttrs (_: key: theme.${key}) roles;
    hex = builtins.mapAttrs (_: key: themeNoHash.${key}) roles;
    rgb = key: "rgb:${themeNoHash.${key}}";
    ansi = map (key: theme.${key}) slots;
  }
