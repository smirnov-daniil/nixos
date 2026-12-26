{
  lib,
  self,
  ...
}: {
  flake.nixosModules.aku-configuration = import ../_configuration.nix {inherit lib self;} {
    directory = ../../../hosts/aku;
  };
}
