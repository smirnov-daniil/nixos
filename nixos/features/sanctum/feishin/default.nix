import ../_service.nix "feishin" ({
  config,
  lib,
  sanctum,
  ...
}: {
  registry = {
    domain = lib.mkDefault "music.${sanctum.domain}";
    port = lib.mkDefault 4534;
  };

  config.services.feishin = {
    enable = true;
    domain = "music.localhost";
    settings = {
      ANALYTICS_DISABLED = "true";
      SERVER_NAME = lib.mkDefault config.networking.hostName;
      SERVER_URL = lib.mkDefault "https://${sanctum.services.navidrome.domain or "navidrome.${sanctum.domain}"}";
      SERVER_TYPE = "navidrome";
    };
    nginx = {
      enable = true;
      virtualHost.listen = [
        {
          addr = "127.0.0.1";
          inherit (sanctum.services.feishin) port;
        }
      ];
    };
  };
})
