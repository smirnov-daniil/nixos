{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) genAttrs mkForce mkIf mkMerge;
  cfg = config.sanctum.media;
  inherit (cfg) mediaDir stateDir;
  fresh = cfg.mode == "fresh";
  adopt = cfg.mode == "adopt";
  roots = {
    sonarr = "tv";
    radarr = "movies";
    lidarr = "music";
  };
  categories = roots // {prowlarr = "prowlarr";};
  libraries = map (name: "${mediaDir}/${name}") (builtins.attrValues roots);
  downloads = "${mediaDir}/downloads";
  torrent = "${downloads}/torrent";
  paths = genAttrs (builtins.attrValues categories) (name: "${torrent}/${name}");
  shared = [downloads torrent "${torrent}/default" "${torrent}/temp"] ++ builtins.attrValues paths;
  profile = "${stateDir}/qbittorrent";
  qdir = "${profile}/qBittorrent";
  session = ''
    [LegalNotice]
    Accepted=true
    [BitTorrent]
    Session\ResumeDataStorageType=${cfg.resumeStorage}
    Session\DefaultSavePath=${torrent}/default
    Session\TempPathEnabled=true
    Session\TempPath=${torrent}/temp
    Session\DisableAutoTMMByDefault=false
    Session\UseCategoryPathsInManualMode=false
    Session\DisableAutoTMMTriggers\CategoryChanged=false
    Session\DisableAutoTMMTriggers\DefaultSavePathChanged=true
    Session\DisableAutoTMMTriggers\CategorySavePathChanged=true
    [Preferences]
    WebUI\Address=127.0.0.1
    WebUI\LocalHostAuth=true
  '';
  privateDir = user: {
    d = {
      inherit user;
      group = "media";
      mode = "0700";
    };
  };
  freshDirs = pkgs.writeText "sanctum-media-dirs.conf" (lib.concatLines (
    (map (path: "d ${path} 2775 root media -") ([mediaDir] ++ libraries))
    ++ (map (path: "d ${path} 2770 root media -") shared)
  ));
in {
  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = !lib.hasPrefix "${mediaDir}/" "${stateDir}/" && !lib.hasPrefix "${stateDir}/" "${mediaDir}/";
        message = "sanctum.media: separate the media and private state trees.";
      }
      {
        assertion = lib.all (name: config.nixflix.${name}.mediaDirs == ["${mediaDir}/${roots.${name}}"] && config.nixflix.${name}.config.mediaManagement.copyUsingHardlinks) (builtins.attrNames roots);
        message = "sanctum.media: use the common media roots and hardlink imports.";
      }
    ];
    nixflix = {
      downloadsDir = downloads;
      downloadarr = {
        enable = !adopt && !cfg.restoredCredentials;
        qbittorrent = mkIf (!cfg.restoredCredentials) {
          inherit categories;
          username._secret = config.sops.secrets."media/qbittorrent/username".path;
          prowlarrCategoryMappings = genAttrs ["sonarr" "radarr" "lidarr" "sonarr-anime" "radarr-anime"] (_: []);
        };
      };
      torrentClients.qbittorrent = {
        enable = true;
        openFirewall = false;
        profileDir = profile;
        webuiPort = config.sanctum.qbittorrent.port;
        password = mkIf (!cfg.restoredCredentials) {_secret = config.sops.secrets."media/qbittorrent/password".path;};
        downloadsDir = torrent;
        categories =
          if adopt
          then {}
          else paths;
      };
    };
    sops.templates."qBittorrent.conf" = mkIf (!adopt && !cfg.restoredCredentials) {
      owner = "qbittorrent";
      mode = "0400";
      restartUnits = ["qbittorrent.service"];
      content =
        session
        + ''
          WebUI\Username=${config.sops.placeholder."media/qbittorrent/username"}
          WebUI\Password_PBKDF2=${config.sops.placeholder."media/qbittorrent/pbkdf2"}
        '';
    };
    services.qbittorrent = {
      serverConfig = mkForce {};
      configFile = mkIf (!adopt && !cfg.restoredCredentials) config.sops.templates."qBittorrent.conf".path;
    };
    systemd = {
      tmpfiles.settings = mkMerge [
        {
          "10-nixflix" = mkForce {
            ${stateDir}.d = {
              mode = "0711";
              user = "root";
              group = "root";
            };
          };
          "10-qbittorrent" = mkForce (genAttrs [profile qdir "${qdir}/config" "${qdir}/downloads"] (_: privateDir "qbittorrent"));
          qbittorrent = mkForce {};
          "10-jellyfin"."${stateDir}/jellyfin" = privateDir "jellyfin";
        }
        (lib.mapAttrs' (name: _: lib.nameValuePair "10-${name}" (mkForce {"${stateDir}/${name}" = privateDir name;})) roots)
      ];
      services = {
        nixflix-setup-dirs = {
          path = [pkgs.util-linux pkgs.btrfs-progs pkgs.coreutils];
          script = mkForce ''
            set -eu
            test "$(findmnt -rn -o FSTYPE,FSROOT -M ${mediaDir})" = "btrfs /media"
            ${lib.optionalString cfg.legacyDownloads ''test "$(findmnt -rn -o FSTYPE,FSROOT -M /srv/qbittorrent)" = "btrfs /qbittorrent"''}
            rootid=$(btrfs inspect-internal rootid ${mediaDir})
            for path in ${lib.escapeShellArgs (libraries ++ shared)}; do
              test "$(realpath -m "$path")" = "$path"
              ${lib.optionalString fresh ''if ! test -e "$path"; then continue; fi''}
              test -d "$path"
              test "$(findmnt -rn -o TARGET -T "$path")" = ${mediaDir}
              test "$(btrfs inspect-internal rootid "$path")" = "$rootid"
            done
            ${lib.optionalString fresh ''${pkgs.systemd}/bin/systemd-tmpfiles --create ${freshDirs}''}
            ${pkgs.systemd}/bin/systemd-tmpfiles --create --prefix=${profile} 10-qbittorrent.conf
          '';
        };
        qbittorrent = {
          unitConfig.AssertPathExists = mkIf adopt ["${qdir}/config/qBittorrent.conf" "${qdir}/config/categories.json" "${qdir}/data"];
          serviceConfig.InaccessiblePaths = ["${qdir}/downloads"] ++ map (p: "-${p}") libraries;
          serviceConfig.LoadCredential = mkIf cfg.restoredCredentials ["webui:${stateDir}/.qbittorrent-webui"];
          preStart = mkIf cfg.restoredCredentials (lib.mkBefore ''
            set -eu
            umask 077
            test -s "$CREDENTIALS_DIRECTORY/webui"
            conf=$(mktemp ${qdir}/config/.new.XXXXXX)
            cat ${pkgs.writeText "qbittorrent-session.conf" session} "$CREDENTIALS_DIRECTORY/webui" > "$conf"
            mv -fT "$conf" ${qdir}/config/qBittorrent.conf
          '');
        };
      };
    };
  };
}
