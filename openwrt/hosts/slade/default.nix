{
  self,
  lib,
  ...
}: {
  flake = {
    openwrtModules = {
      slade-hardware = import ./hardware.nix;
      slade-configuration = import ./configuration.nix {
        inherit lib;
        inherit (self) nixosConfigurations;
      } (import ../../../hosts/slade);
    };
    openwrtConfigurations.slade = import ../.. {
      inherit lib;
      modules = with self.openwrtModules; [slade-hardware slade-configuration];
    };
  };
}
