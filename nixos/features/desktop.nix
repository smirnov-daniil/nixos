{self, ...}: {
  flake.nixosModules.desktop = {
    imports = [self.nixosModules.desktop-components];
    networking.networkmanager.enable = true;
    time.timeZone = "Europe/Moscow";
  };
}
