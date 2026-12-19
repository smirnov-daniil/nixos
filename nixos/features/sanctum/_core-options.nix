{
  config,
  lib,
  ...
}:
with lib; let
  http = import ./_http.nix {
    inherit lib;
    inherit (config) sanctum;
  };
  baseDomain = config.sanctum.domain;
  enabled = filterAttrs (_: service: service.enable) config.sanctum.services;
  local =
    mapAttrsToList (name: service: nameValuePair name service.port)
    (filterAttrs (_: service: service.reverseProxy && service.port != null && service.port > 0) enabled);
  other = concatLists (mapAttrsToList (name: ports: map (nameValuePair name) ports) config.sanctum.tcpPorts);
  byPort = groupBy (listener: toString listener.value) (local ++ other);
  domains = config.sanctum.reservedDomains ++ map (service: service.domain) (attrValues enabled);
  byDomain = groupBy (domain: toLower (removeSuffix "." domain)) domains;
in {
  options.sanctum = {
    displayName = mkOption {
      type = types.nonEmptyStr;
      default = config.networking.hostName or "localhost";
      description = "Server name shown to users and in local monitoring.";
    };

    domain = mkOption {
      type = types.str;
      default = "localhost";
      description = "Base domain";
    };

    ip = mkOption {
      type = types.str;
      default = "0.0.0.0";
      description = "IP address";
    };

    terminalUser = mkOption {
      type = types.str;
      default = "server";
      description = "Account used by interactive admin services such as the browser terminal.";
    };

    tcpPorts = mkOption {
      internal = true;
      type = types.attrsOf (types.listOf types.port);
      default = {};
      description = "TCP listeners sharing loopback or wildcard addresses with registered services.";
    };

    reservedDomains = mkOption {
      internal = true;
      type = types.listOf types.str;
      default = [];
      description = "Domains claimed outside the service registry.";
    };

    services = mkOption {
      type = types.attrsOf (types.submodule ({
        name,
        config,
        ...
      }: {
        options = {
          enable = mkEnableOption "Enable ${name} service";
          domain = mkOption {
            type = types.str;
            default = "${name}.${baseDomain}";
            description = "Domain for ${name}";
          };
          url = mkOption {
            type = types.str;
            readOnly = true;
            default = http.url config.domain;
            description = "Public HTTPS URL including the configured port.";
          };
          port = mkOption {
            type = types.nullOr types.port;
            default = null;
            description = "Port for ${name}";
          };
          description = mkOption {
            type = types.str;
            default = name;
            description = "Description for ${name}";
          };
          reverseProxy = mkOption {
            type = types.bool;
            default = true;
            description = "Generate the generic single-port nginx proxy; disable for a custom virtual host.";
          };
          allowedNetworks = mkOption {
            type = types.listOf types.str;
            default = [];
            example = ["100.64.0.0/10"];
            description = "Client networks admitted to the service; empty means public. Real client IPs are used even behind the SSH-over-TLS dispatcher.";
          };
          homepage = {
            enable = mkEnableOption "Enable homepage for service";

            siteMonitor = mkOption {
              type = types.nullOr types.str;
              default = null;
              description = "Server-side health URL; null monitors the public service URL.";
            };
            widget = mkOption {
              type = types.nullOr types.attrs;
              default = null;
              description = "Optional Homepage service widget configuration (no plaintext secrets).";
            };

            category = mkOption {
              type = types.str;
              default = "Services";
              description = "Category for homepage";
            };
            name = mkOption {
              type = types.str;
              default = name;
              description = "Display name in homepage";
            };
            icon = mkOption {
              type = types.str;
              default = "${name}.svg";
              description = "Icon for homepage";
            };
            description = mkOption {
              type = types.str;
              default = name;
              description = "Description for homepage";
            };
          };
        };
      }));
      default = {};
      description = "Sanctum services configuration";
    };
  };

  config.assertions =
    mapAttrsToList (name: service: {
      assertion = service.reverseProxy -> (service.port != null && service.port > 0);
      message = "sanctum.services.${name}: a generic reverse proxy requires a nonzero port.";
    })
    enabled
    ++ mapAttrsToList (domain: owners: {
      assertion = length owners == 1;
      message = "sanctum: domain '${domain}' is claimed more than once.";
    })
    byDomain
    ++ mapAttrsToList (port: owners: {
      assertion = port != "0" && length owners == 1;
      message = "sanctum: TCP port ${port} must be nonzero and unique for ${concatMapStringsSep ", " (owner: owner.name) owners}.";
    })
    byPort;
}
