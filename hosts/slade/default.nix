{
  self,
  lib,
  ...
}: {
  flake.openwrtConfigurations.slade = import ../../openwrt {
    inherit lib;
    modules = with self.openwrtModules; [slade-hardware slade-configuration];
  };
}
