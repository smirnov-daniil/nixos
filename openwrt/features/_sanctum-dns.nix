{
  host,
  server,
}: {
  config,
  lib,
  ...
}: let
  inherit (server) sanctum;
  inherit (sanctum.nginx) sshOverTls;
  inherit (config.networking.lan) cidr;
  accessible = lib.filter (service:
    service.enable && (service.allowedNetworks == [] || lib.elem cidr service.allowedNetworks) && builtins.hasAttr service.domain server.services.nginx.virtualHosts)
  (builtins.attrValues sanctum.services);
  domains = [sanctum.domain] ++ lib.optional sshOverTls.enable sshOverTls.domain ++ map (service: service.domain) accessible;
in {
  features.dns.overrides = lib.mkIf sanctum.nginx.enable (lib.genAttrs domains (_: host));
}
