import ../_service.nix "lidarr" ({name, ...}: {
  registry = {
    port = 8686;
    description = "Music collection manager";
    homepage = {
      enable = true;
      category = "Media";
      description = "Music collection manager";
    };
  };

  config = {
    users.groups.media = {};
    services.lidarr = {
      enable = true;
      user = name;
      group = "media";
      dataDir = "/srv/${name}";
    };
  };
})
