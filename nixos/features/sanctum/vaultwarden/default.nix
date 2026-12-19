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
  options = {
    port = lib.mkOption {
      type = lib.types.port;
      default = 8222;
      description = "Порт Vaultwarden";
    };
    enableAdmin = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Включить админ панель";
    };
  };

  registry = {
    domain = lib.mkDefault "vault.${sanctum.domain}";
    inherit (cfg) port;
    description = "Password Manager";
    homepage = {
      enable = true;
      name = "Vaultwarden";
      description = "Password Manager";
    };
  };

  config = {
    sops.secrets.vaultwarden.owner = "vaultwarden";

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
