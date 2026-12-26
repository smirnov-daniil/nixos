{
  lib,
  self,
  ...
}: {
  flake.nixosModules.lich-configuration = import ../_configuration.nix {inherit lib self;} {
    directory = ../../../hosts/lich;
  };
}
