import ../_service.nix "sonarr" ({name, ...}: {
  registry = {
    port = 8989;
    description = "TV show manager";
    homepage = {
      enable = true;
      category = "Media";
      description = "TV show collection manager";
    };
  };

  config = {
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
