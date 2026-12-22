import ../_service.nix "homepage" ({
  cfg,
  config,
  http,
  lib,
  sanctum,
  ...
}: let
  inherit (cfg) overview;
  visible = lib.filterAttrs (_: service: service.enable && service.homepage.enable) sanctum.services;
  sections = [
    {
      name = "Daily";
      keys = ["jellyfin" "jellyseerr" "navidrome" "feishin" "vaultwarden" "microbin" "skinem"];
    }
    {
      name = "Library";
      keys = ["sonarr" "radarr" "lidarr" "bazarr"];
    }
    {
      name = "Downloads";
      keys = ["qbittorrent" "prowlarr" "updaterr"];
    }
    {
      name = "Admin";
      keys = ["cockpit" "ttyd"];
    }
  ];
  sectionNames = map (section: section.name) sections;
  sectionKeys = lib.concatMap (section: section.keys) sections;
  sectionOf = key: (lib.findFirst (section: lib.elem key section.keys) {name = visible.${key}.homepage.category;} sections).name;
  keys =
    if overview.enable
    then builtins.filter (key: visible ? ${key}) sectionKeys ++ lib.subtractLists sectionKeys (builtins.attrNames visible)
    else builtins.attrNames visible;
  byCategory = builtins.groupBy (key:
    if overview.enable
    then sectionOf key
    else visible.${key}.homepage.category)
  keys;
  categories =
    if overview.enable
    then builtins.filter (name: byCategory ? ${name}) sectionNames ++ lib.subtractLists sectionNames (builtins.attrNames byCategory)
    else builtins.attrNames byCategory;
  extras =
    if overview.enable && overview.mediaWidgets && (sanctum.media.enable or false)
    then import ./_widgets.nix {inherit config lib sectionOf;}
    else {
      widgets = {};
      calendar = [];
    };
  link = key: let
    service = visible.${key};
    inherit (service) homepage;
    widget = extras.widgets.${key} or homepage.widget;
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
      // lib.optionalAttrs (widget != null) {inherit widget;};
  };
  metric = name: value: {
    ${name}.widget = {
      type = "glances";
      url = "http://127.0.0.1:${toString config.services.glances.port}";
      metric = value;
      chart = false;
      version = 4;
    };
  };
  temperature = lib.optional (cfg.temperatureSensor != null) (metric "CPU Temp" "sensor:${cfg.temperatureSensor}");
  network = lib.optional (cfg.networkInterface != null) (metric "Network" "network:${cfg.networkInterface}");
  metrics =
    if overview.enable
    then
      [(metric "CPU" "cpu") (metric "RAM" "memory")]
      ++ temperature
      ++ network
      ++ [(metric "System disk" "fs:/")]
      ++ lib.optional (overview.mediaDisk != null) (metric "Media disk" "fs:${overview.mediaDisk}")
    else
      [(metric "Info" "info")]
      ++ temperature
      ++ [(metric "Processes" "process")]
      ++ network;
  groups = map (category: {${category} = map link byCategory.${category};}) categories;
  overviewCSS = ''
    html.dark.theme-slate {
      --color-50: 236 239 244;
      --color-100: 229 233 240;
      --color-200: 229 233 240;
      --color-300: 216 222 233;
      --color-400: 129 161 193;
      --color-500: 136 192 208;
      --color-600: 94 129 172;
      --color-700: 67 76 94;
      --color-800: 46 52 64;
      --color-900: 36 41 51;
    }
    .service-card {
      background-color: #3b4252 !important;
      border: 1px solid #434c5e;
      box-shadow: none !important;
      margin-bottom: 0.375rem !important;
    }
    .service-card:hover {
      background-color: #434c5e !important;
      border-color: #88c0d0;
    }
    .service-group-name {
      color: #88c0d0 !important;
      font-size: 1rem !important;
    }
    .services-list {
      margin-top: 0.375rem !important;
    }
    .service-icon {
      width: 2.5rem !important;
    }
    .service-name {
      padding-top: 0.25rem !important;
      padding-bottom: 0.25rem !important;
    }
    .service[data-name="CPU"] .service-container .top-3,
    .service[data-name="CPU Temp"] .service-container .opacity-50 {
      display: none;
    }
    #layout-groups {
      margin: 1rem;
    }
    @media (max-width: 767px) {
      #layout-groups {
        margin: 0.5rem;
      }
      .services-list:has(> .service[data-name="CPU"]) {
        grid-template-columns: repeat(2, minmax(0, 1fr));
      }
    }
    @media (min-width: 768px) and (max-width: 1279px) {
      #layout-groups > .services-group:not([class~="md:basis-1/2"]) {
        flex-basis: 100%;
      }
      #layout-groups > .services-group[class~="md:basis-1/2"] {
        flex-basis: 50%;
      }
    }
  '';
in {
  description = "Homepage dashboard";
  options = {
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

    overview = {
      enable = lib.mkEnableOption "compact Nord layout with system metrics and services grouped by purpose";
      mediaWidgets = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Add media application widgets and the release calendar when the media stack is enabled.";
      };
      mediaDisk = lib.mkOption {
        type = lib.types.nullOr lib.types.nonEmptyStr;
        default = null;
        example = "/srv/media";
        description = "Mount point of the data disk shown next to the root file system; null hides it.";
      };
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
    port = lib.mkDefault 8080;
    description = "Dashboard";
  };

  config = {
    sanctum.tcpPorts.glances = [config.services.glances.port];
    services.glances.enable = true;

    services.homepage-dashboard = {
      enable = true;

      listenPort = cfg.port;

      allowedHosts = http.authority sanctum.services.homepage.domain;

      customCSS =
        lib.optionalString overview.enable overviewCSS
        + ''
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

      settings =
        {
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
            ++ map (category: {
              ${category} = {
                header = true;
                style = "column";
              };
            })
            categories
            ++ map (lib.mapAttrs (_: _: {
              header = true;
              style = "row";
              columns = 1;
            }))
            extras.calendar;
          headerStyle = "clean";
          statusStyle = "dot";
          hideVersion = "true";
        }
        // lib.optionalAttrs overview.enable {
          theme = "dark";
          color = "slate";
          fullWidth = true;
        };

      services = groups ++ lib.optional (cfg.misc != []) {Misc = cfg.misc;} ++ [{Glances = metrics;}] ++ extras.calendar;
    };
  };
})
