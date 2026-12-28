{self, ...}: {
  flake.modules.nixos.system = {
    config,
    lib,
    ...
  }: {
    imports = with self.modules.nixos; [nix net];
    options.profiles.system.enable = lib.mkEnableOption "system defaults";
    config = lib.mkIf config.profiles.system.enable {
      time.timeZone = lib.mkDefault "Europe/Moscow";
      features.nix.enable = lib.mkDefault true;
      features.net.enable = lib.mkDefault true;
      networking.networkmanager.enable = lib.mkDefault true;
    };
  };
}
