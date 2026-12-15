import ../_service.nix "radarr" ({name, ...}: {
  registry = {
    port = 7878;
    description = "Movie collection manager";
    homepage = {
      enable = true;
      category = "Media";
      description = "Movie collection manager";
    };
  };

  config = {
    users.groups.media = {};
    services.radarr = {
      enable = true;
      dataDir = "/srv/${name}";
      openFirewall = false;
      user = name;
      group = "media";
    };
  };
})
