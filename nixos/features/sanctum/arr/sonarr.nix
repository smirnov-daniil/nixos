import ../_service.nix "sonarr" ({
  lib,
  name,
  sanctum,
  ...
}: {
  registry = {
    port = 8989;
    description = "TV show manager";
    homepage = {
      enable = true;
      category = "Media";
      description = "TV show collection manager";
    };
  };

  config = lib.mkIf (!(sanctum.media.enable or false)) {
    users.groups.media = {};
    services.sonarr = {
      enable = true;
      dataDir = "/srv/${name}";
      openFirewall = false;
      user = name;
      group = "media";
    };
  };
})
