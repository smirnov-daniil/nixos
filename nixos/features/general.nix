{self, ...}: {
  flake.nixosModules.general = {
    config,
    lib,
    ...
  }: {
    imports = [
      self.nixosModules.user-environment
      self.nixosModules.nix
      self.nixosModules.net
    ];

    user-environment.extraGroups = ["wheel"] ++ lib.optional config.networking.networkmanager.enable "networkmanager";
  };
}
