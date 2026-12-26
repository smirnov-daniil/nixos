{self, ...}: {
  flake.nixosModules.zen-browser = {
    imports = [self.nixosModules.browser];
  };
}
