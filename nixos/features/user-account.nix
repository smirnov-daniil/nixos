{self, ...}: {
  flake.nixosModules.user-account = {
    imports = [self.modules.nixos.user-account];
    features.user-account.enable = true;
  };
  flake.modules.nixos.user-account = {
    config,
    lib,
    ...
  }: let
    inherit (config.preferences.user) name;
  in {
    imports = [self.nixosModules.preferences];

    options.features.user-account.enable = lib.mkEnableOption "the primary user account";
    config.users.users = lib.mkIf config.features.user-account.enable {
      ${name} = {
        isNormalUser = true;
        description = "${name}'s account";
      };
    };
  };
}
