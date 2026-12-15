import ../_service.nix "lidarr" ({
  lib,
  name,
  sanctum,
  ...
}: {
  registry = {
    port = 8686;
    description = "Music collection manager";
    homepage = {
      enable = true;
      category = "Media";
      description = "Music collection manager";
    };
  };

  config = lib.mkIf (!(sanctum.media.enable or false)) {
    users.groups.media = {};
    services.lidarr = {
      enable = true;
      user = name;
      group = "media";
      dataDir = "/srv/${name}";
    };
  };
})
