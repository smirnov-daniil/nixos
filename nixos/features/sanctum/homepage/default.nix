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
        layout = [
          {
            Glances = {
              header = false;
              style = "row";
              columns = 4;
            };
          }
          {
            Services = {
              header = true;
              style = "column";
            };
          }
          {
            Media = {
              header = true;
              style = "column";
            };
          }
          {
            Downloads = {
              header = true;
              style = "column";
            };
          }
          {
            Monitoring = {
              header = true;
              style = "column";
            };
          }
        ];
        headerStyle = "clean";
        statusStyle = "dot";
        hideVersion = "true";
      };

      services =
        groups
        ++ [{Misc = cfg.misc;}]
        ++ [
          {
            Glances = let
              port = toString config.services.glances.port;
            in [
              {
                Info = {
                  widget = {
                    type = "glances";
                    url = "http://localhost:${port}";
                    metric = "info";
                    chart = false;
                    version = 4;
                  };
                };
              }
              {
                "CPU Temp" = {
                  widget = {
                    type = "glances";
                    url = "http://localhost:${port}";
                    metric = "sensor:Package id 0";
                    chart = false;
                    version = 4;
                  };
                };
              }
              {
                Processes = {
                  widget = {
                    type = "glances";
                    url = "http://localhost:${port}";
                    metric = "process";
                    chart = false;
                    version = 4;
                  };
                };
              }
              {
                Network = {
                  widget = {
                    type = "glances";
                    url = "http://localhost:${port}";
                    metric = "network:enp3s0";
                    chart = false;
                    version = 4;
                  };
                };
              }
            ];
          }
        ];
    };
  };
})
