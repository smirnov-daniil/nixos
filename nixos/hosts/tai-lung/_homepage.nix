{widgetKeys}: {
  config,
  lib,
  ...
}: let
  inherit (config.sanctum) homepage media;
  widgets = homepage.enable && homepage.overview.enable && homepage.overview.mediaWidgets && media.enable;
in {
  sops.secrets = lib.mkIf widgets (lib.genAttrs (map (key: "homepage/${key}") widgetKeys) (_: {
    restartUnits = ["homepage-dashboard.service"];
  }));

  systemd.services.homepage-dashboard = lib.mkIf homepage.enable {
    environment =
      {
        HOSTNAME = "127.0.0.1";
      }
      // lib.optionalAttrs widgets (lib.listToAttrs (map (key: lib.nameValuePair "HOMEPAGE_FILE_${key}" "%d/${key}") widgetKeys));
    serviceConfig.LoadCredential = lib.optionals widgets (map (key: "${key}:${config.sops.secrets."homepage/${key}".path}") widgetKeys);
  };
  services.glances.extraArgs = lib.mkIf homepage.enable ["--webserver" "--bind" "127.0.0.1"];
}
