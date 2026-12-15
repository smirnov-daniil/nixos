import ../_service.nix "jellyseerr" ({
  cfg,
  lib,
  sanctum,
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

  config.services.seerr = lib.mkIf (!(sanctum.media.enable or false)) {
    enable = true;
    inherit (cfg) port;
  };
})
