{
  inputs,
  lib,
  self,
  ...
}: {
  flake.nixosModules.gru-configuration = import ./_configuration.nix {inherit inputs lib self;} {};
}
