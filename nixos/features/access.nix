{self, ...}: {
  flake.modules.nixos.access = {
    lib,
    config,
    ...
  }: let
    inherit (config.access) wheel;
    wslGrantsWheel = (config.wsl.enable or false) && config.wsl.defaultUser == name;
    inherit (config.features.user-account) name;
  in {
    imports = [self.modules.nixos.user-account];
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
        ${name}.extraGroups = lib.mkAfter (lib.optional (!wslGrantsWheel) "wheel" ++ lib.optional config.networking.networkmanager.enable "networkmanager");
      };
    };
  };
}
