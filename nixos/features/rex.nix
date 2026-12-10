{inputs, ...}: {
  flake.nixosModules.rex = inputs.rex.nixosModules.default;
}
