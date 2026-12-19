import ../_service.nix "vaultwarden" ({
  cfg,
  config,
  inputs,
  lib,
  sanctum,
  ...
}: {
  imports = [inputs.sops-nix.nixosModules.default];
  description = "Vaultwarden password manager";

  registry = {
    domain = lib.mkDefault "vault.${sanctum.domain}";
    port = lib.mkDefault 8222;
    description = "Password Manager";
    homepage = {
      enable = true;
      name = "Vaultwarden";
      description = "Password Manager";
    };
  };

  config = {
    sops.secrets.vaultwarden = {
      owner = "vaultwarden";
      restartUnits = ["vaultwarden.service"];
    };

    services.vaultwarden = {
      enable = true;
      dbBackend = "sqlite";
      config = {
        DOMAIN = sanctum.services.vaultwarden.url;
        ROCKET_PORT = cfg.port;
        SIGNUPS_ALLOWED = false;
        ROCKET_ADDRESS = "127.0.0.1";
      };
      environmentFile = config.sops.secrets.vaultwarden.path;
    };
  };
})
