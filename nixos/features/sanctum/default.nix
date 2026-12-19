{self, ...}: let
  serviceNames = [
    "cockpit"
    "croc"
    "homepage"
    "microbin"
    "nginx"
    "skinem"
    "ttyd"
    "updaterr"
    "vaultwarden"
  ];
in {
  _module.args.sanctumServiceNames = serviceNames;

  flake.nixosModules.sanctum.imports =
    [self.nixosModules.sanctum-core]
    ++ map (name: self.nixosModules."sanctum-${name}") serviceNames;
}
