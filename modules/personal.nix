{self, ...}: {
  flake.modules.nixos.personal = {
    config,
    lib,
    ...
  }: {
    imports = with self.modules.nixos; [environment nh-clean];
    options.profiles.personal.enable = lib.mkEnableOption "personal CLI defaults";
    config = lib.mkIf config.profiles.personal.enable {
      system.stateVersion = lib.mkDefault "25.11";
      features.environment.enable = lib.mkDefault true;
      programs.nano.defaultEditor = lib.mkDefault false;
      programs.nh.enable = lib.mkDefault true;
      programs.nh.clean.enable = lib.mkDefault config.programs.nh.enable;
    };
  };
}
