{self, ...}: {
  flake.nixosModules.net = {
    pkgs,
    lib,
    ...
  }: {
    imports = [self.nixosModules.preferences];

    networking = {
      networkmanager = {
        plugins = lib.mkDefault [pkgs.networkmanager-l2tp];
        wifi.backend = lib.mkDefault "iwd";
      };

      wireless.iwd = {
        settings = {
          IPv6 = {
            Enabled = lib.mkDefault true;
          };
          Settings = {
            AutoConnect = lib.mkDefault true;
          };
        };
      };
      nameservers = lib.mkDefault ["1.1.1.1" "8.8.8.8" "77.88.8.8"];

      nftables.enable = lib.mkDefault true;
    };
  };
}
