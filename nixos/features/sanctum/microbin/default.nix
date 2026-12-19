import ../_service.nix "microbin" ({
  cfg,
  config,
  inputs,
  lib,
  pkgs,
  sanctum,
  self,
  ...
}: let
  service = sanctum.services.microbin;
in {
  imports = [inputs.sops-nix.nixosModules.default];
  options.port = lib.mkOption {
    type = lib.types.port;
    default = 8069;
    description = "microbin port";
  };

  options.maxUploadMiB = lib.mkOption {
    type = lib.types.ints.positive;
    default = 9;
    description = "Maximum upload in MiB. The proxy reserves one more MiB for the multipart request.";
  };

  registry = {
    domain = lib.mkDefault "bin.${sanctum.domain}";
    inherit (cfg) port;
    description = "Minimal paste bin service.";
    homepage = {
      enable = true;
      icon = "microbin.png";
    };
  };

  config = {
    services.nginx.virtualHosts = lib.mkIf ((sanctum.nginx.enable or false) && service.reverseProxy) {
      ${service.domain}.locations."/".extraConfig = "client_max_body_size ${toString (cfg.maxUploadMiB + 1)}m;";
    };

    sops.secrets.microbin = {};

    services.microbin = {
      enable = true;
      package = lib.mkDefault self.packages.${pkgs.stdenv.hostPlatform.system}.microbin-nord;
      settings = {
        MICROBIN_WIDE = true;
        MICROBIN_MAX_FILE_SIZE_UNENCRYPTED_MB = cfg.maxUploadMiB;
        MICROBIN_MAX_FILE_SIZE_ENCRYPTED_MB = lib.min 256 cfg.maxUploadMiB;
        MICROBIN_PUBLIC_PATH = "${service.url}/";
        MICROBIN_BIND = "127.0.0.1";
        MICROBIN_PORT = cfg.port;
        MICROBIN_HIDE_LOGO = true;
        MICROBIN_HIGHLIGHTSYNTAX = true;
        MICROBIN_HIDE_HEADER = true;
        MICROBIN_HIDE_FOOTER = true;
      };
      passwordFile = config.sops.secrets.microbin.path;
    };
  };
})
