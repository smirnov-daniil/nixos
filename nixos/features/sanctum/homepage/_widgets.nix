{
  config,
  lib,
  sectionOf,
}: let
  layout = import ../media/_layout.nix {inherit config lib;};
  inherit (config.sanctum) services;
  variable = name: "{{HOMEPAGE_FILE_${name}}}";
  widget = type: settings:
    lib.nameValuePair (layout.alias type) ({
        inherit type;
        url = layout.url type;
      }
      // settings);
  keyed = type: settings: widget type ({key = variable "${lib.toUpper type}_KEY";} // settings);
  integration = type: let
    service = services.${layout.alias type};
  in {
    inherit type;
    service_group = sectionOf (layout.alias type);
    service_name = service.homepage.name;
    baseUrl = service.url;
  };
in {
  widgets = lib.listToAttrs [
    (keyed "jellyfin" {
      version = 2;
      enableBlocks = true;
      enableNowPlaying = true;
      enableMediaControl = false;
      fields = ["movies" "series" "episodes" "songs"];
    })
    (keyed "seerr" {fields = ["pending" "approved" "available"];})
    (keyed "radarr" {
      enableQueue = true;
      fields = ["wanted" "missing" "queued" "movies"];
    })
    (keyed "sonarr" {
      enableQueue = true;
      fields = ["wanted" "queued" "series"];
    })
    (keyed "prowlarr" {})
    (widget "qbittorrent" {
      username = variable "QBITTORRENT_USERNAME";
      password = variable "QBITTORRENT_PASSWORD";
      enableLeechProgress = true;
    })
  ];
  calendar = [
    {
      Calendar = [
        {
          "Release calendar" = {
            icon = "mdi-calendar-month";
            widget = {
              type = "calendar";
              view = "monthly";
              firstDayInWeek = "monday";
              showTime = true;
              integrations = map integration ["sonarr" "radarr"];
            };
          };
        }
      ];
    }
  ];
}
