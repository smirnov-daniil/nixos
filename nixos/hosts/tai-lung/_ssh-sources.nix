{
  lib,
  link,
  lanNetworks,
  deployFrom,
}:
assert lib.assertMsg (builtins.isList deployFrom && deployFrom != [] && lib.allUnique deployFrom && lib.all (name: lib.elem name ["lan" "mesh"]) deployFrom)
"Tai Lung deployFrom must select lan, mesh or both, without duplicates.";
  lib.concatMap (name:
    if name == "lan"
    then lanNetworks
    else lib.optionals (link != null) link.prefixes)
  deployFrom
