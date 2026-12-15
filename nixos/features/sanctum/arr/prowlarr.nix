import ../_service.nix "prowlarr" ({
  lib,
  name,
  sanctum,
  ...
}: {
  registry = {
    port = 9696;
    description = "Indexer manager";
    homepage = {
      enable = true;
      category = "Media";
      description = "PVR indexer manager";
    };
  };

  config.services.prowlarr = lib.mkIf (!(sanctum.media.enable or false)) {
    enable = true;
    dataDir = "/srv/${name}";
    openFirewall = false;
  };
})
