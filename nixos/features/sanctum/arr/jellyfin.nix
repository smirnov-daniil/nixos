import ../_service.nix "jellyfin" ({
  cfg,
  lib,
  name,
  pkgs,
  sanctum,
  ...
}: let
  useNixflix = sanctum.media.enable or false;
  index = "${pkgs.jellyfin-web}/share/jellyfin-web/index.html";
  inject = ''s#</head>#<script src=\"configurationpage?name=skip-intro-button.js\"></script></head>#'';
  patchedIndex = pkgs.runCommand "jellyfin-index.html" {} ''
    sed "${inject}" ${index} > $out
    grep -q 'skip-intro-button.js' $out
  '';
in {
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

    systemd.services.jellyfin.serviceConfig.BindReadOnlyPaths = lib.mkIf useNixflix ["${patchedIndex}:${index}"];
    nixpkgs.overlays = lib.mkIf (!useNixflix) [
      (_final: prev: {
        jellyfin-web = prev.jellyfin-web.overrideAttrs (
          _finalAttrs: _previousAttrs: {
            installPhase = ''
              runHook preInstall

              # this is the important line
              sed -i "${inject}" dist/index.html

              mkdir -p $out/share
              cp -a dist $out/share/jellyfin-web

              runHook postInstall
            '';
          }
        );
      })
    ];

    services.jellyfin = lib.mkIf (!useNixflix) {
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
