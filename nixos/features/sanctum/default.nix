{
  config,
  lib,
  self,
  ...
}: {
  options.sanctumServiceNames = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [];
    internal = true;
    apply = lib.sort builtins.lessThan;
  };

  config.flake.nixosModules.sanctum.imports =
    [self.nixosModules.sanctum-core]
    ++ map (name: self.nixosModules."sanctum-${name}") config.sanctumServiceNames;
}
