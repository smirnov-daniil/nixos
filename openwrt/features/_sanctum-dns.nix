{nixosConfigurations}: {
  config,
  lib,
  ...
}: let
  cfg = config.features.sanctum-dns;
  host = cfg.dnsHost;
  server = nixosConfigurations.${host}.config;
  inherit (server) sanctum;
  inherit (sanctum.nginx) sshOverTls;
  inherit (config.networking.lan) cidr;
  accessible = lib.filter (service:
    service.enable && (service.allowedNetworks == [] || lib.elem cidr service.allowedNetworks) && builtins.hasAttr service.domain server.services.nginx.virtualHosts)
  (builtins.attrValues sanctum.services);
  domains = [sanctum.domain] ++ lib.optional sshOverTls.enable sshOverTls.domain ++ map (service: service.domain) accessible;
in {
  options.features.sanctum-dns = {
    enable = lib.mkEnableOption "DNS records for accessible Sanctum services";
    dnsHost = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
    };
  };
  config.features.dns.overrides = lib.mkIf cfg.enable (
    assert lib.assertMsg (host != null && config.networking.lan.hosts ? ${host} && nixosConfigurations ? ${host}) "Sanctum DNS requires a NixOS host on the LAN";
      lib.mkIf sanctum.nginx.enable (lib.genAttrs domains (_: host))
  );
}
