{lib}: allowed: settings: let
  paths = map (lib.splitString ".") allowed;
  valid = path: value:
    if builtins.elem path paths
    then !builtins.isAttrs value && (!builtins.isList value || lib.all (item: !builtins.isAttrs item && !builtins.isList item) value)
    else builtins.isAttrs value && value != {} && check path value;
  check = path: attrs:
    lib.all (name: let
      next = path ++ [name];
    in
      lib.assertMsg (valid next attrs.${name}) "Unsupported settings.${lib.showOption next}")
    (builtins.attrNames attrs);
in
  assert lib.assertMsg (builtins.isAttrs settings) "Expected a set of settings";
  assert check [] settings; settings
