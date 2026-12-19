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

  config = {
    sanctum.reservedDomains = [config.services.feishin.domain];
    services.feishin = {
      enable = true;
      domain = lib.mkDefault "feishin.localhost";
      settings =
        {ANALYTICS_DISABLED = "true";}
        // lib.optionalAttrs ((sanctum.services.navidrome.enable or false) && sanctum.services.navidrome.reverseProxy && (sanctum.nginx.enable or false)) {
          SERVER_NAME = lib.mkDefault sanctum.displayName;
          SERVER_URL = lib.mkDefault sanctum.services.navidrome.url;
          SERVER_TYPE = lib.mkDefault "navidrome";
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
  };
})
