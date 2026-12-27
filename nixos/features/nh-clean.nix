{self, ...}: {
  flake.nixosModules.nh-clean = {
    imports = [self.modules.nixos.nh-clean];
    programs.nh.enable = true;
    programs.nh.clean.enable = true;
  };
  flake.modules.nixos.nh-clean = {
    config,
    pkgs,
    lib,
    ...
  }: {
    config.programs.nh = lib.mkIf config.programs.nh.enable {
      package = lib.mkOverride ((lib.mkOptionDefault null).priority - 1) self.packages.${pkgs.stdenv.hostPlatform.system}.nh;
      clean.extraArgs = lib.mkIf config.programs.nh.clean.enable (lib.mkDefault "--keep 5 --keep-since 7d");
    };
  };
}
