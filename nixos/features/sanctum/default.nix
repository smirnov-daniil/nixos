{self, ...}: let
  serviceNames = [
    "bazarr"
    "cockpit"
    "croc"
    "homepage"
    "jellyfin"
    "jellyseerr"
    "lidarr"
    "microbin"
    "nginx"
    "prowlarr"
    "qbittorrent"
    "radarr"
    "sonarr"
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
