{self, ...}: {
  flake.modules.nixos.wsl-no-wifi = {
    lib,
    config,
    ...
  }: {
    imports = [self.modules.nixos.wsl];
    options.features.wsl-no-wifi.enable = lib.mkEnableOption "disabling Wi-Fi management under WSL";
    config.networking = lib.mkIf config.features.wsl-no-wifi.enable {
      networkmanager.unmanaged = ["type:wifi"];
      wireless.enable = lib.mkForce false;
      wireless.iwd.enable = lib.mkForce false;
    };
    config.assertions = [
      {
        assertion = !config.features.wsl-no-wifi.enable || config.wsl.enable;
        message = "wsl-no-wifi requires WSL.";
      }
    ];
  };
}
