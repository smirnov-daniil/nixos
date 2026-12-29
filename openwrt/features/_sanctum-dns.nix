{nixosConfigurations}: {
  config,
  lib,
  ...
}: let
  cfg = config.features.sanctum;
  host = cfg.host;
  valid = host != null && config.networking.lan.hosts ? ${host} && nixosConfigurations ? ${host};
  server = nixosConfigurations.${host}.config;
  inherit (server) sanctum;
  inherit (sanctum.nginx) sshOverTls;
  inherit (config.networking.lan) cidr;
  accessible = lib.filter (service:
    service.enable && (service.allowedNetworks == [] || lib.elem cidr service.allowedNetworks) && builtins.hasAttr service.domain server.services.nginx.virtualHosts)
  (builtins.attrValues sanctum.services);
  domains = [sanctum.domain] ++ lib.optional sshOverTls.enable sshOverTls.domain ++ map (service: service.domain) accessible;
in {
  options.features.sanctum = {
    dns = lib.mkEnableOption "DNS records for accessible Sanctum services";
    forwardWeb = lib.mkEnableOption "WAN forwarding to the Sanctum HTTP and HTTPS ports";
    host = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
    };
  };
  config.features = {
    dns.overrides = lib.mkIf cfg.dns (
      assert lib.assertMsg valid "Sanctum DNS requires a NixOS host on the LAN";
        lib.mkIf sanctum.nginx.enable (lib.genAttrs domains (_: host))
    );
    firewall.forwards = lib.mkIf cfg.forwardWeb (
      assert lib.assertMsg valid "Sanctum forwarding requires a NixOS host on the LAN";
      assert lib.assertMsg sanctum.nginx.enable "Sanctum forwarding requires sanctum.nginx.enable on the target"; {${host}.tcp = [sanctum.nginx.httpPort sanctum.nginx.httpsPort];}
    );
  };
}
