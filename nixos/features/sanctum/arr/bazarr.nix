import ../_service.nix "bazarr" ({
  config,
  name,
  ...
}: {
  registry = {
    inherit (config.services.bazarr.settings.general) port;
    description = "Subtitle manager";
    homepage = {
      enable = true;
      category = "Media";
      description = "Subtitle manager";
    };
  };

  config = {
    users.groups.media = {};
    services.bazarr = {
      enable = true;
      user = name;
      group = "media";
      dataDir = "/srv/${name}";
    };
  };
})
