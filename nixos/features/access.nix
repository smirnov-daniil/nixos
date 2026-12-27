{self, ...}: {
  flake.modules.nixos.access = {
    lib,
    config,
    ...
  }: let
    inherit (config.access) wheel;
    inherit (config.preferences.user) name;
  in {
    imports = [self.nixosModules.preferences];
    options.access = {
      wheel = lib.mkEnableOption "wheel membership for the primary user";
    };
    config = {
      assertions = [
        {
          assertion = !wheel || (config.users.users.${name}.isNormalUser or false);
          message = "access.wheel requires a normal primary user.";
        }
      ];
      users.users = lib.mkIf wheel {
        ${name}.extraGroups = lib.mkAfter (import ./_wheel-groups.nix {inherit config lib;});
      };
    };
  };
}
