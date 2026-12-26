{self, ...}: {
  flake.nixosModules.user-environment = {
    pkgs,
    config,
    lib,
    ...
  }: let
    cfg = config."user-environment";
  in {
    imports = [self.nixosModules.environment];

    options."user-environment" = {
      nhPackage = lib.mkOption {
        type = lib.types.package;
        default = self.packages.${pkgs.stdenv.hostPlatform.system}.nh;
      };
      extraGroups = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
      };
    };

    config = {
      users.users.${config.preferences.user.name}.extraGroups = cfg.extraGroups;

      programs.nh = {
        enable = true;
        package = cfg.nhPackage;
        clean = {
          enable = true;
          extraArgs = "--keep 5 --keep-since 7d";
        };
      };
    };
  };
}
