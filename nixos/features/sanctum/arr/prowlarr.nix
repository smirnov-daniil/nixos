import ../_service.nix "prowlarr" ({name, ...}: {
  registry = {
    port = 9696;
    description = "Indexer manager";
    homepage = {
      enable = true;
      category = "Media";
      description = "PVR indexer manager";
    };
  };

  config.services.prowlarr = {
    enable = true;
    dataDir = "/srv/${name}";
    openFirewall = false;
  };
})
