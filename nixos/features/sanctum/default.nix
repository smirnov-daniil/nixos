{self, ...}: let
  serviceNames = [
    "cockpit"
    "croc"
    "feishin"
    "git"
    "homepage"
    "jellystat"
    "microbin"
    "navidrome"
    "nginx"
    "pecunia"
    "scrutiny"
    "skinem"
    "ttyd"
    "updaterr"
    "uptime-kuma"
    "vaultwarden"
  ];
in {
  _module.args.sanctumServiceNames = serviceNames;

  flake.nixosModules.sanctum.imports =
    [self.nixosModules.sanctum-core]
    ++ map (name: self.nixosModules."sanctum-${name}") serviceNames;
}
