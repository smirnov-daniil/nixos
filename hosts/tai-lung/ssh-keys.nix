{lib}: let
  sets = {
    admin.server = ./keys/server.pub;
    deploy.deploy = ./keys/deploy.pub;
    operator = {};
    git = {};
  };
  select = role: names:
    assert lib.assertMsg (builtins.isList names && lib.allUnique names && lib.all (name: builtins.isString name && builtins.hasAttr name sets.${role}) names)
    "Tai Lung: invalid or repeated sshKeys.${role} selection.";
      map (name: lib.removeSuffix "\n" (builtins.readFile sets.${role}.${name})) names;
  identity = key: let
    parts = builtins.match "ssh-ed25519[[:blank:]]+([A-Za-z0-9+/]{68})([[:blank:]]+[^[:cntrl:]]*)?" key;
  in
    if parts == null
    then null
    else builtins.head parts;
in {
  resolve = names:
    assert lib.assertMsg (builtins.isAttrs names && builtins.attrNames names == builtins.attrNames sets && names.admin != [])
    "Tai Lung requires admin, deploy, operator and git key selections and an administrator key.";
      lib.mapAttrs select names;
  distinct = keys: let
    ids = map identity (lib.concatLists (builtins.attrValues keys));
  in
    !(lib.elem null ids) && lib.allUnique ids;
}
