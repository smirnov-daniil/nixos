{
  config,
  lib,
  pkgs,
  ...
}: let
  media = config.sanctum.media;
  cfg = media.recyclarr;
  inherit (config.nixflix.torrentClients.qbittorrent) categories;
  apps = ["radarr" "sonarr"];
  all = apps ++ ["lidarr"];
  url = app: "http://127.0.0.1:${toString config.nixflix.${app}.config.hostConfig.port}";
  folder = app: categories.${builtins.baseNameOf (lib.head config.nixflix.${app}.mediaDirs)};
  client = names: {
    after = map (app: "${app}.service") names;
    unitConfig.ConditionPathExists = media.requiredPaths;
    serviceConfig = {
      ProtectSystem = "strict";
      PrivateTmp = true;
      NoNewPrivileges = true;
      UMask = "0007";
    };
  };
  withXml = mode: names: command: {
    serviceConfig = {
      LoadCredential = map (app: "${app}.xml:${media.stateDir}/${app}/config.xml") names;
      ExecStart = lib.mkForce "${pkgs.python3}/bin/python3 -I -B ${./arr-client.py} ${mode} ${command}";
    };
  };
  profile = app: {
    trash_id = cfg.profiles.${app};
    name = cfg.profileName;
    reset_unmatched_scores.enabled = false;
  };
  sync = pkgs.writeText "recyclarr.yml" (lib.concatMapStrings (app: ''
      ${app}:
        ${cfg.instancePrefix}-${app}:
          base_url: ${url app}
          api_key: !env_var ${lib.toUpper app}_API_KEY
          quality_profiles: ${builtins.toJSON [(profile app)]}
    '')
    apps);
  extraction = (pkgs.formats.toml {}).generate "unpackerr.conf" config.services.unpackerr.settings;
in {
  options.sanctum.media = {
    recyclarr = {
      enable = lib.mkEnableOption "quality profile updates with Recyclarr";
      instancePrefix = lib.mkOption {
        type = lib.types.strMatching "[a-z0-9_-]+";
        default = "media";
      };
      profileName = lib.mkOption {type = lib.types.nonEmptyStr;};
      profiles = lib.genAttrs apps (_: lib.mkOption {type = lib.types.strMatching "[0-9a-f]{32}";});
    };
    unpackerr.enable = lib.mkEnableOption "archive extraction in the torrent categories";
  };

  config = lib.mkIf media.enable (lib.mkMerge [
    (lib.mkIf cfg.enable {
      services.recyclarr = {
        enable = true;
        configuration = lib.mkIf media.configureApplications (lib.genAttrs apps (app: {
          "${cfg.instancePrefix}-${app}" = {
            base_url = url app;
            api_key._secret = config.sops.secrets."media/${app}/api".path;
            quality_profiles = [(profile app)];
          };
        }));
      };
      systemd.services.recyclarr = lib.mkMerge [
        (client apps)
        (lib.mkIf (!media.configureApplications) (withXml "recyclarr" apps "${lib.getExe config.services.recyclarr.package} sync --config ${sync}"))
        {preStart = lib.mkIf (!media.configureApplications) (lib.mkForce "");}
      ];
    })
    (lib.mkIf media.unpackerr.enable {
      services.unpackerr = {
        enable = true;
        group = "media";
        settings =
          {
            parallel = 1;
            interval = "5m";
          }
          // lib.genAttrs all (app: [
            {
              url = url app;
              paths = [(folder app)];
              protocols = "torrent";
              delete_orig = false;
              delete_delay = "-1s";
            }
          ]);
      };
      systemd.services.unpackerr = lib.mkMerge [
        (client all)
        (withXml "unpackerr" all "${lib.getExe config.services.unpackerr.package} --config=${extraction}")
        {
          serviceConfig = {
            ReadWritePaths = map folder all;
            Nice = 10;
            IOSchedulingClass = "idle";
          };
        }
      ];
    })
  ]);
}
