{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (config.sanctum.media) stateDir;
  profiles = {
    radarr = "0896c29d74de619df168d23b98104b22";
    sonarr = "9d142234e45d6143785ac55f5a9e8dc9";
  };
  url = app: "http://127.0.0.1:${toString config.nixflix.${app}.config.hostConfig.port}";
  categories = {
    lidarr = "music";
    sonarr = "tv";
    radarr = "movies";
  };
  apps = builtins.attrNames profiles;
  all = apps ++ ["lidarr"];
  client = mode: names: command: {
    after = map (app: "${app}.service") names;
    unitConfig.ConditionPathExists = ["${stateDir}/.enabled"];
    serviceConfig = {
      LoadCredential = map (app: "${app}.xml:${stateDir}/${app}/config.xml") names;
      ExecStart = lib.mkForce "${pkgs.python3}/bin/python3 -I -B ${./media/arr-client.py} ${mode} ${command}";
      ProtectSystem = "strict";
      PrivateTmp = true;
      NoNewPrivileges = true;
      UMask = "0007";
    };
  };
  sync = pkgs.writeText "recyclarr.yml" (lib.concatMapStrings (app: ''
      ${app}:
        tai-${app}:
          base_url: ${url app}
          api_key: !env_var ${lib.toUpper app}_API_KEY
          quality_profiles:
            - trash_id: ${profiles.${app}}
              name: Tai Lung 1080p
              reset_unmatched_scores:
                enabled: false
    '')
    apps);
  extraction = (pkgs.formats.toml {}).generate "unpackerr.conf" ({
      parallel = 1;
      interval = "5m";
    }
    // lib.genAttrs all (app: [
      {
        url = url app;
        paths = [config.nixflix.torrentClients.qbittorrent.categories.${categories.${app}}];
        protocols = "torrent";
        delete_orig = false;
        delete_delay = "-1s";
      }
    ]));
in {
  services.recyclarr = {
    enable = true;
    schedule = "Sun *-*-* 05:15:00";
  };
  systemd.services.recyclarr = lib.mkMerge [
    (client "recyclarr" apps "${lib.getExe config.services.recyclarr.package} sync --config ${sync}")
    {preStart = lib.mkForce "";}
  ];
  services.unpackerr = {
    enable = true;
    group = "media";
  };
  systemd.services.unpackerr = lib.mkMerge [
    (client "unpackerr" all "${lib.getExe config.services.unpackerr.package} --config=${extraction}")
    {
      serviceConfig = {
        ReadWritePaths = map (name: config.nixflix.torrentClients.qbittorrent.categories.${name}) ["movies" "tv" "music"];
        Nice = 10;
        IOSchedulingClass = "idle";
      };
    }
  ];
}
