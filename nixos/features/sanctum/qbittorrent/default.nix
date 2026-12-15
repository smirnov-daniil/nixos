import ../_service.nix "qbittorrent" ({
  cfg,
  lib,
  name,
  sanctum,
  ...
}: {
  options.port = lib.mkOption {
    type = lib.types.port;
    default = 8888;
  };

  registry = {
    inherit (cfg) port;
    description = "Bit Torrent Client";
    homepage = {
      enable = true;
      category = "Media";
      description = "Bit Torrent Client";
    };
  };

  config = lib.mkIf (!(sanctum.media.enable or false)) {
    users.groups.media = {};
    services.qbittorrent = {
      enable = true;
      group = "media";
      user = name;
      profileDir = "/srv/${name}";
      webuiPort = cfg.port;

      serverConfig = {
        LegalNotice.Accepted = true;
        Preferences = {
          WebUI = {
            # AlternativeUIEnabled = true;
            # RootFolder = "''${pkgs.vuetorrent}/share/vuetorrent";
            Username = "papa_mama";
            Password_PBKDF2 = "@ByteArray(mqlctynfhD/toUDwfYTliw==:WXOiaRobiwIP3cLZr1u/sFaJ3rHLZ16rLflEuKaxzBf1ChG+8fNSyGHGy5v8nhA60rUN9dqHSeZPsUjIVqQlNA==)";
          };
        };
      };
    };
  };
})
