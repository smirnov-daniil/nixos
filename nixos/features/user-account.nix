{self, ...}: {
  flake.nixosModules.user-account = {config, ...}: let
    inherit (config.preferences.user) name;
  in {
    imports = [self.nixosModules.preferences];

    config.users.users.${name} = {
      isNormalUser = true;
      description = "${name}'s account";
    };
  };
}
