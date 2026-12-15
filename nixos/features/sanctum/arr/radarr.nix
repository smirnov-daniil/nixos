import ../_service.nix "radarr" ({
  lib,
  name,
  sanctum,
  ...
}: {
  registry = {
    port = 7878;
    description = "Movie collection manager";
    homepage = {
      enable = true;
      category = "Media";
      description = "Movie collection manager";
    };
  };

  config = lib.mkIf (!(sanctum.media.enable or false)) {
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
