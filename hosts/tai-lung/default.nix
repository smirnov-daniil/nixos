{
  inputs,
  self,
  ...
}: let
  inherit (import ../../nixos/hosts/_lib.nix {inherit inputs;}) mkHost;
  node = self.nixosConfigurations.tai-lung;
  modules = [
    self.nixosModules.tai-lung-configuration
    self.nixosModules.tai-lung-hardware
  ];
in {
  flake = {
    nixosModules.tai-lung.imports = modules;
    nixosConfigurations.tai-lung = mkHost {
      modules = [self.nixosModules.tai-lung];
    };

    deploy.nodes = import ../../nixos/hosts/tai-lung/_node.nix {inherit inputs node;};
  };
}
