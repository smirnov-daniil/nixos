{self, ...}: {
  flake.nixosModules.net = {
    imports = [self.modules.nixos.net];
    features.net.enable = true;
  };
  flake.modules.nixos.net = {
    config,
    pkgs,
    lib,
    ...
  }: {
    imports = [self.nixosModules.preferences];

    options.features.net.enable = lib.mkEnableOption "local network defaults";
    config.networking = lib.mkIf config.features.net.enable {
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
