import ../_service.nix "jellyfin" ({
  cfg,
  lib,
  name,
  ...
}: {
  options.port = lib.mkOption {
    type = lib.types.port;
    default = 8096;
    description = "Jellyfin HTTP port";
  };

  registry = {
    inherit (cfg) port;
    description = "Self-hosted media server";
    homepage = {
      enable = true;
      category = "Media";
      description = "Self-hosted media server";
    };
  };

  config = {
    users.groups.media = {};

    nixpkgs.overlays = [
      (_final: prev: {
        jellyfin-web = prev.jellyfin-web.overrideAttrs (
          _finalAttrs: _previousAttrs: {
            installPhase = ''
              runHook preInstall

              # this is the important line
              sed -i "s#</head>#<script src=\"configurationpage?name=skip-intro-button.js\"></script></head>#" dist/index.html

              mkdir -p $out/share
              cp -a dist $out/share/jellyfin-web

              runHook postInstall
            '';
          }
        );
      })
    ];

    services.jellyfin = {
      enable = true;
      openFirewall = false;
      user = name;
      group = "media";

      dataDir = "/srv/${name}/data";
      configDir = "/srv/${name}/config";
      cacheDir = "/srv/${name}/cache";

      # Optional, but usually a good idea to keep explicit:
      # package = pkgs.jellyfin;
    };
  };
})
