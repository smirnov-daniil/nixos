import ../_service.nix "bazarr" ({
  config,
  name,
  sanctum,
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
      dataDir =
        if sanctum.media.enable or false
        then "${sanctum.media.stateDir}/${name}"
        else "/srv/${name}";
    };
  };
})
