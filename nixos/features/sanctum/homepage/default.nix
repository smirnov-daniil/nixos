import ../_service.nix "homepage" ({
  cfg,
  config,
  http,
  lib,
  sanctum,
  ...
}: let
  visible = builtins.filter (service: service.enable && service.homepage.enable) (builtins.attrValues sanctum.services);
  byCategory = builtins.groupBy (service: service.homepage.category) visible;
  link = service: let
    inherit (service) homepage;
    href = service.url;
  in {
    ${homepage.name} =
      {
        inherit href;
        inherit (homepage) icon description;
        siteMonitor =
          if homepage.siteMonitor == null
          then href
          else homepage.siteMonitor;
      }
      // lib.optionalAttrs (homepage.widget != null) {inherit (homepage) widget;};
  };
  metric = name: value: {
    ${name}.widget = {
      type = "glances";
      url = "http://localhost:${toString config.services.glances.port}";
      metric = value;
      chart = false;
      version = 4;
    };
  };
  metrics =
    [(metric "Info" "info")]
    ++ lib.optional (cfg.temperatureSensor != null) (metric "CPU Temp" "sensor:${cfg.temperatureSensor}")
    ++ [(metric "Processes" "process")]
    ++ lib.optional (cfg.networkInterface != null) (metric "Network" "network:${cfg.networkInterface}");
  groups = lib.mapAttrsToList (category: services: {${category} = map link services;}) byCategory;
in {
  description = "Homepage dashboard";
  options = {
    port = lib.mkOption {
      type = lib.types.port;
      default = 8080;
      description = "Port for homepage";
    };

    title = lib.mkOption {
      type = lib.types.str;
      default = "Sanctum Dashboard";
      description = "Dashboard title";
    };

    temperatureSensor = lib.mkOption {
      type = lib.types.nullOr lib.types.nonEmptyStr;
      default = null;
    };
    networkInterface = lib.mkOption {
      type = lib.types.nullOr lib.types.nonEmptyStr;
      default = null;
    };

    misc = lib.mkOption {
      default = [];
      type = lib.types.listOf (
        lib.types.attrsOf (
          lib.types.submodule {
            options = {
              description = lib.mkOption {
                type = lib.types.str;
              };
              href = lib.mkOption {
                type = lib.types.str;
              };
              siteMonitor = lib.mkOption {
                type = lib.types.str;
              };
              icon = lib.mkOption {
                type = lib.types.str;
              };
            };
          }
        )
      );
    };
  };

  registry = {
    domain = lib.mkDefault "home.${sanctum.domain}";
    inherit (cfg) port;
    description = "Dashboard";
  };

  config = {
    sanctum.tcpPorts.glances = [config.services.glances.port];
    services.glances.enable = true;

    services.homepage-dashboard = {
      enable = true;

      listenPort = cfg.port;

      allowedHosts = http.authority sanctum.services.homepage.domain;

      customCSS = ''
        body, html {
          font-family: SF Pro Display, Helvetica, Arial, sans-serif !important;
        }
        .font-medium {
          font-weight: 700 !important;
        }
        .font-light {
          font-weight: 500 !important;
        }
        .font-thin {
          font-weight: 400 !important;
        }
        #information-widgets {
          padding-left: 1.5rem;
          padding-right: 1.5rem;
        }
        div#footer {
          display: none;
        }
        .services-group.basis-full.flex-1.px-1.-my-1 {
          padding-bottom: 3rem;
        };
      '';

      settings = {
        inherit (cfg) title;
        layout =
          [
            {
              Glances = {
                header = false;
                style = "row";
                columns = builtins.length metrics;
              };
            }
          ]
          ++ lib.mapAttrsToList (category: _: {
            ${category} = {
              header = true;
              style = "column";
            };
          })
          byCategory;
        headerStyle = "clean";
        statusStyle = "dot";
        hideVersion = "true";
      };

      services = groups ++ lib.optional (cfg.misc != []) {Misc = cfg.misc;} ++ [{Glances = metrics;}];
    };
  };
})
