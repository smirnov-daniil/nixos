{self, ...}: {
  flake.nixosModules.general = {
    imports = [
      self.nixosModules.user-environment
      self.nixosModules.user-wheel
      self.nixosModules.nix
      self.nixosModules.net
    ];
  };
}
