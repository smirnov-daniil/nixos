{lib}: pair: let
  inherit (pair) keyboard mouse from to;
  yamlId = name:
    if builtins.match "([0-9]+(E[0-9]+)?|0B[01]+)" name != null
    then builtins.toJSON name
    else name;
  device = name: builtins.isString name && builtins.match "[0-9A-F]{8}" name != null;
in
  assert lib.assertMsg (builtins.isAttrs pair && builtins.attrNames pair == ["from" "keyboard" "mouse" "to"]) "Expected local.solaar with keyboard, mouse, from and to";
  assert lib.assertMsg (device keyboard && device mouse && keyboard != mouse) "Expected two different Solaar device IDs";
  assert lib.assertMsg (builtins.isInt from && builtins.isInt to && builtins.elem from [0 1] && builtins.elem to [0 1] && from != to) "Expected two distinct Solaar hosts, 0 and 1";
  # Logi Options+ has no Linux build, so it cannot send the mouse back to
  # Windows when the keyboard's Easy-Switch key is pressed here. The MX Keys
  # Mini (C2A1F3DE) reports CHANGE_HOST before it leaves, with data[0] set
  # to the host being LEFT (1 = gru), not the target, so with two hosts
  # the target is implied: send the MX Master 4 (64E42C7A) to host 0
  # (VILGAX, Windows). Needs rework if a third host is paired.
    ''
      %YAML 1.3
      ---
      - Device: ${yamlId keyboard}
      - Feature: CHANGE_HOST
      - TestBytes: [0, 1, 1, ${toString from}]
      - Set: [${yamlId mouse}, change-host, ${toString to}]
      ...
    ''
