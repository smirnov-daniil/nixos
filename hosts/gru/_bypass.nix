{
  self,
  inputs,
  secret,
}: {
  config,
  lib,
  ...
}: let
  client = config.services.browsec-headless;
  active = client.desktop.enable && client.enable;
in {
  imports = [
    inputs.browsec-headless.nixosModules.desktop
    self.nixosModules.preferences
    inputs.sops-nix.nixosModules.default
  ];

  services.browsec-headless = {
    enable = lib.mkDefault client.desktop.enable;
    desktop = {
      user = config.preferences.user.name;
    };
    auth = lib.mkIf active {
      credentialsFile = config.sops.secrets.${secret}.path;
      autoLogin = true;
      autoRelogin = true;
    };
  };
  sops.secrets = lib.mkIf active {
    ${secret} = {
      owner = "root";
      restartUnits = ["browsec-headless.service"];
    };
  };
}
