{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) genAttrs mkForce mkIf mkMerge;
  cfg = config.sanctum.media;
  inherit (cfg) mediaDir stateDir;
  inherit (cfg) configureApplications;
  volume = config.fileSystems.${mediaDir} or null;
  subvolumes =
    if volume == null
    then []
    else map (option: lib.removePrefix "/" (lib.removePrefix "subvol=" option)) (lib.filter (lib.hasPrefix "subvol=") volume.options);
  layout = import ./_layout.nix {inherit config lib;};
  inherit (layout) roots categories downloads torrent paths state;
  libraries = builtins.attrValues roots;
  shared = [downloads torrent "${torrent}/default" "${torrent}/temp"] ++ builtins.attrValues paths;
  owners = lib.genAttrs (layout.daemons ++ layout.downloaders) (name: let
    user = config.users.users.${name};
  in "${toString user.uid}:${toString config.users.groups.${user.group}.gid}");
  savedPeers =
    lib.getAttrs (layout.arr ++ ["jellyfin" "qbittorrent"]) layout.ports
    // lib.optionalAttrs config.services.flaresolverr.enable {flaresolverr = config.services.flaresolverr.port;};
  profile = state.qbittorrent;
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
  libraryDirs = pkgs.writeText "sanctum-media-dirs.conf" (lib.concatLines (
    (map (path: "d ${path} 2775 root media -") ([mediaDir] ++ libraries))
    ++ (map (path: "d ${path} 2770 root media -") shared)
  ));
in {
  options.sanctum.media.subvolume = lib.mkOption {
    type = lib.types.strMatching "[A-Za-z0-9_@-]+(/[A-Za-z0-9_@-]+)*";
    default =
      if subvolumes == []
      then "media"
      else builtins.head subvolumes;
    description = "Expected Btrfs subvolume relative to its top level. Defaults to the configured mount or media for external mounts.";
  };
  config = mkIf cfg.enable {
    system.switch.inhibitors =
      {
        "sanctum.media.mediaDir" = mediaDir;
        "sanctum.media.stateDir" = stateDir;
        "sanctum.media.subvolume" = cfg.subvolume;
        "sanctum.media.resumeStorage" = cfg.resumeStorage;
      }
      // lib.mapAttrs' (name: value: lib.nameValuePair "sanctum.media.owner.${name}" value) owners
      // lib.optionalAttrs (!configureApplications) (lib.mapAttrs' (name: port:
        lib.nameValuePair "sanctum.media.savedConnections.${name}" (toString port))
      savedPeers);
    assertions = [
      {
        assertion = volume == null || (volume.fsType == "btrfs" && subvolumes == [cfg.subvolume]);
        message = "sanctum.media: ${mediaDir} must mount one Btrfs subvolume with subvol=${cfg.subvolume}.";
      }
      {
        assertion = !lib.hasPrefix "${mediaDir}/" "${stateDir}/" && !lib.hasPrefix "${stateDir}/" "${mediaDir}/";
        message = "sanctum.media: separate the media and private state trees.";
      }
      {
        assertion = lib.all (name: config.nixflix.${name}.mediaDirs == [roots.${name}] && config.nixflix.${name}.config.mediaManagement.copyUsingHardlinks) (builtins.attrNames roots);
        message = "sanctum.media: use the common media roots and hardlink imports.";
      }
    ];
    nixflix = {
      downloadsDir = downloads;
      downloadarr = {
        enable = configureApplications;
        qbittorrent = mkIf configureApplications {
          inherit categories;
          username._secret = config.sops.secrets."media/qbittorrent/username".path;
          prowlarrCategoryMappings = genAttrs (layout.libraries ++ map (name: "${name}-anime") layout.videos) (_: []);
        };
      };
      torrentClients.qbittorrent = {
        enable = true;
        openFirewall = false;
        profileDir = profile;
        webuiPort = lib.mkDefault 8888;
        password = mkIf configureApplications {_secret = config.sops.secrets."media/qbittorrent/password".path;};
        downloadsDir = torrent;
        categories = paths;
      };
    };
    sops.templates."qBittorrent.conf" = mkIf configureApplications {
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
      configFile = mkIf configureApplications config.sops.templates."qBittorrent.conf".path;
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
          "10-jellyfin".${state.jellyfin} = privateDir "jellyfin";
        }
        (lib.mapAttrs' (name: _: lib.nameValuePair "10-${name}" (mkForce {${state.${name}} = privateDir name;})) roots)
      ];
      services = {
        nixflix-setup-dirs = {
          path = [pkgs.util-linux pkgs.btrfs-progs pkgs.coreutils];
          script = mkForce ''
            set -eu
            test "$(findmnt -rn -o FSTYPE,FSROOT -M ${mediaDir})" = "btrfs /${cfg.subvolume}"
            rootid=$(btrfs inspect-internal rootid ${mediaDir})
            for path in ${lib.escapeShellArgs (libraries ++ shared)}; do
              test "$(realpath -m "$path")" = "$path"
              ${lib.optionalString configureApplications ''if ! test -e "$path"; then continue; fi''}
              test -d "$path"
              test "$(findmnt -rn -o TARGET -T "$path")" = ${mediaDir}
              test "$(btrfs inspect-internal rootid "$path")" = "$rootid"
            done
            ${lib.optionalString configureApplications ''${pkgs.systemd}/bin/systemd-tmpfiles --create ${libraryDirs}''}
            ${pkgs.systemd}/bin/systemd-tmpfiles --create --prefix=${profile} 10-qbittorrent.conf
          '';
        };
        qbittorrent = {
          serviceConfig.InaccessiblePaths = ["${qdir}/downloads"] ++ map (p: "-${p}") libraries;
          serviceConfig.LoadCredential = mkIf (!configureApplications) ["webui:${layout.webui}"];
          preStart = mkIf (!configureApplications) (lib.mkBefore ''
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
