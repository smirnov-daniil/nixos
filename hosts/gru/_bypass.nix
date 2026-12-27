{
  self,
  inputs,
  secret,
  sourceCountry,
  providers ? {},
}: let
  binding = {
    config,
    lib,
    ...
  }: let
    client = config.services.browsec-headless;
    active = client.desktop.enable && client.enable;
  in {
    imports = [
      self.nixosModules.preferences
      inputs.sops-nix.nixosModules.default
    ];

    services.browsec-headless = {
      enable = lib.mkDefault client.desktop.enable;
      desktop = {
        enable = true;
        user = config.preferences.user.name;
      };
      auth = lib.mkIf active {
        credentialsFile = config.sops.secrets.${secret}.path;
        inherit sourceCountry;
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
  };
  adapters =
    providers
    // {
      browsec-desktop = [inputs.browsec-headless.nixosModules.desktop binding];
    };
in
  name:
    if name == null
    then []
    else adapters.${name} or (throw "gru: unknown desktop bypass ${name}")
