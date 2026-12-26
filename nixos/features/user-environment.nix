{self, ...}: {
  flake.nixosModules.user-environment = {
    imports = [
      self.nixosModules.environment
      self.nixosModules.nh-clean
      ./_user-groups.nix
    ];
  };
}
