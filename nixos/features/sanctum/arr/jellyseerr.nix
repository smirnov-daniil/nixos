import ../_service.nix "jellyseerr" ({
  cfg,
  lib,
  ...
}: {
  options.port = lib.mkOption {
    type = lib.types.port;
    default = 5055;
  };

  registry = {
    inherit (cfg) port;
    description = "Media request manager";
    homepage = {
      enable = true;
      category = "Media";
      description = "Media request and discovery manager";
    };
  };

  config.services.seerr = {
    enable = true;
    inherit (cfg) port;
  };
})
