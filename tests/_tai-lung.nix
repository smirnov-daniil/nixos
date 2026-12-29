{
  config,
  inputs,
  lib,
  system,
  pkgs,
}: let
  inherit (config) sanctum;
  inherit (sanctum) media;
  units = config.systemd.services;
  inherit (media) preferences;
  layout = import ../nixos/features/sanctum/media/_layout.nix {inherit config lib;};
  volumes = import ../hosts/tai-lung/_volumes.nix {inherit lib;};
  operator = config.features.user-account.name;
  deploy = config.features.deploy-rs.server;
  account = config.users.users.${deploy.user};
  passwordless = lib.filter (rule: lib.any (command: lib.elem "NOPASSWD" (command.options or [])) rule.commands) config.security.sudo.extraRules;
  state = media.stateDir;
  unit = name: config.systemd.units."${name}.service".text;
  guarded = name: lib.all (path: lib.elem path (lib.toList units.${name}.unitConfig.ConditionPathExists)) media.requiredPaths;
  enabled = name: units.${name}.enable or false;
  persistentPaths =
    lib.genAttrs layout.arr (name: config.nixflix.${name}.dataDir)
    // {
      bazarr = config.services.bazarr.dataDir;
      jellyfin = config.nixflix.jellyfin.dataDir;
      qbittorrent = config.services.qbittorrent.profileDir;
      seerr = units.seerr.environment.CONFIG_DIRECTORY;
    };
  mediaWrites =
    lib.genAttrs layout.libraries (_: [media.mediaDir])
    // {
      qbittorrent = [layout.torrent];
      bazarr = [layout.roots.sonarr layout.roots.radarr];
      jellyfin = lib.optional (media.jellyfinAlias != null) media.jellyfinAlias;
    };
  profile = name: lib.hasInfix "${name}-preferences.json" (unit name);
  ownership = assert persistentPaths == layout.state // {jellyfin = "${layout.state.jellyfin}/data";};
  assert config.nixflix.jellyfin.configDir == "${state}/jellyfin/config" && config.nixflix.jellyfin.cacheDir == "${state}/jellyfin/cache";
  assert !media.configureApplications && !config.nixflix.downloadarr.enable;
  assert !lib.hasInfix volumes.qbittorrent config.systemd.units.${layout.setup}.text;
  assert config.users.groups.media.gid == config.nixflix.globals.gids.media && config.boot.kernel.sysctl."fs.protected_hardlinks" == 1;
  assert lib.elem "${state}/.enabled" media.requiredPaths;
  assert lib.all guarded (layout.daemons ++ [(lib.removeSuffix ".service" layout.setup)]);
  assert lib.all (name: !lib.hasInfix "/run/secrets/media/" (unit name)) layout.daemons;
  assert lib.hasInfix "jellyfin-index.html" (unit "jellyfin") == lib.elem "jellyfin" preferences.applications;
  assert lib.all profile preferences.applications;
  assert profile "prowlarr" == (config.services.flaresolverr.enable && media.prowlarr.flareSolverrIndexers != []);
  assert units.qbittorrent.serviceConfig.LoadCredential == ["webui:${layout.webui}"];
  assert lib.all (name: let
    unit = config.systemd.services.${name}.serviceConfig;
  in
    unit.ProtectSystem
    == "strict"
    && lib.toList unit.ReadWritePaths == [layout.state.${name}] ++ (mediaWrites.${name} or [])
    && lib.elem "-${volumes.qbittorrent}" unit.InaccessiblePaths
    && lib.elem "-${media.mediaDir}/torrent" unit.InaccessiblePaths
    && (unit.IPAddressAllow or []) == []
    && (unit.IPAddressDeny or []) == [])
  layout.daemons;
  assert config.services.qbittorrent.serverConfig == {} && config.services.qbittorrent.configFile == null;
  assert !lib.any (lib.hasPrefix "media/") (builtins.attrNames config.sops.secrets); true;
  music = let
    inherit (layout.trackfs) ready mount;
    library = layout.roots.lidarr;
    lidarr = units.lidarr;
  in
    assert lib.elem "trackfs.service" units.jellyfin.wants;
    assert lib.hasInfix "-trackfs-lidarr/bin/Lidarr " lidarr.serviceConfig.ExecStart;
    assert lib.elem "trackfs.service" lidarr.partOf == media.trackfs.strictLidarr;
    assert lib.elem "trackfs.service" lidarr.bindsTo == media.trackfs.strictLidarr;
    assert lib.elem "trackfs.service" lidarr.wants != media.trackfs.strictLidarr;
    assert !(lib.elem "-${ready}:${library}" (lidarr.serviceConfig.BindReadOnlyPaths or []));
    assert lib.elem "-${ready}:${library}" units.jellyfin.serviceConfig.BindReadOnlyPaths;
      lib.hasInfix "${library} ${layout.paths.music} ${mount} --allow-other" units.trackfs.serviceConfig.ExecStart;
  updaterr = let
    inherit (units.updaterr) environment serviceConfig;
  in
    assert sanctum.services.updaterr.allowedNetworks == sanctum.services.ttyd.allowedNetworks;
    assert lib.all (name: environment."${lib.toUpper name}_URL" == layout.url name) layout.videos;
    assert environment.QBIT_URL == layout.url "qbittorrent" && !(environment ? QBIT_PASSWORD);
    assert serviceConfig.LoadCredential == layout.xmlCredentials layout.videos;
    assert serviceConfig.LoadCredentialEncrypted == ["updaterr-qbit:${sanctum.updaterr.encryptedLogin}"];
    assert serviceConfig.ReadWritePaths == ["${layout.torrent}/updaterr" layout.roots.radarr layout.roots.sonarr];
      guarded "updaterr";
  fetch = assert !(units ? tai-fetch-key);
    lib.all (
      name: let
        service = units.${name};
      in
        (service.environment ? MUSIC_FETCH_CONFIG)
        == (name == "tai-music-fetch")
        && lib.elem "tai-media-keys.service" service.requires
    ) (layout.downloaders ++ ["tai-music-fetch"]);
  provider = media.bypass.provider;
  routing = let
    browsec = config.services.browsec-headless;
    browsecUnit = units.browsec-headless;
    browsecSecret = config.sops.secrets."browsec/credentials";
    browsecProfile = inputs.browsec-headless.packages.${system}.desktop-profile;
    guard = units.browsec-guard;
    proxy = "socks5://${browsec.socks.address}:${toString browsec.socks.port}";
  in
    assert browsec.enable && browsec.tun.enable && browsec.tun.mode == "split";
    assert browsec.tun.users == layout.searchers ++ layout.downloaders && browsec.tun.routing.default == "proxy";
    assert map (rule: rule.ipCidr) browsec.tun.routing.direct == [["10.0.0.0/8" "172.16.0.0/12" "192.168.0.0/16" "fc00::/7"]];
    assert provider.directNetworks == lib.concatMap (rule: rule.ipCidr or []) browsec.tun.routing.direct;
    assert browsec.profile == "${browsecProfile}/app.asar" && builtins.hasContext browsec.profile;
    assert !(browsecUnit.unitConfig ? ConditionPathExists);
    assert browsecSecret.owner == "root" && browsecSecret.mode == "0400" && browsecSecret.restartUnits == ["browsec-headless.service"];
    assert browsec.auth.credentialsFile == browsecSecret.path && browsecSecret.path == "/run/secrets/browsec/credentials";
    assert browsecUnit.serviceConfig.LoadCredential == "browsec.json:${browsecSecret.path}";
    assert lib.hasInfix "--credentials-file %d/browsec.json --source-country ${browsec.auth.sourceCountry} --auto-login --auto-relogin" browsecUnit.serviceConfig.ExecStart;
    assert browsec.socks.address == "127.0.0.1" && !lib.elem browsec.socks.port config.networking.firewall.allowedTCPPorts;
    assert !config.services.flaresolverr.enable || units.flaresolverr.environment.PROXY_URL == proxy;
    assert units.jellyfin.environment.HTTPS_PROXY == proxy;
    assert lib.elem "127.0.0.1" (lib.splitString "," units.jellyfin.environment.NO_PROXY);
    assert lib.elem browsec.controlGroup config.users.users.${operator}.extraGroups && browsec.tun.controlGroup == null;
    assert guard.requiredBy == [] && guard.onFailure == [] && lib.elem "sysinit.target" guard.wantedBy;
      provider.guard == "browsec-guard";
  guardedDownloaders = lib.all (name: let
    unit = units.${name};
    guard = "${provider.guard}.service";
    tunnel = "${provider.tunnel}.service";
  in
    lib.elem guard unit.bindsTo
    && lib.elem guard unit.after
    && lib.elem tunnel unit.wants
    && lib.elem tunnel unit.after
    && lib.all (cidr: lib.elem cidr unit.serviceConfig.IPAddressDeny) provider.directNetworks)
  layout.downloaders;
  guardedSearchers = assert lib.all (name: !lib.elem "${provider.guard}.service" units.${name}.bindsTo) ["sshd" "qbittorrent" "jellyfin"];
    lib.all (name: let
      unit = units.${name};
    in
      unit.serviceConfig.User
      == name
      && config.users.users.${name}.uid == config.nixflix.globals.uids.${name}
      && lib.elem "${provider.guard}.service" unit.bindsTo
      && lib.elem "${name}.service" units.${provider.guard}.before)
    layout.searchers;
  tls = name: let
    service = sanctum.services.${name};
    host = config.services.nginx.virtualHosts.${service.domain};
  in
    (host.forceSSL && host.enableACME || host.onlySSL && host.useACMEHost == service.domain)
    && host.locations."/".proxyPass == "http://127.0.0.1:${toString service.port}";
  published = name: sanctum.nginx.enable && (sanctum.services.${name}.enable or false) && sanctum.services.${name}.reverseProxy;
  navidrome = config.services.nginx.virtualHosts.${sanctum.services.navidrome.domain};
  rex = config.features.rex-session;
  personal = let
    service = config.systemd.user.services.rex;
  in
    assert config.users.users.${operator}.linger && service.unitConfig.ConditionUser == operator;
    assert service.enable && lib.elem "default.target" service.wantedBy && !service.restartIfChanged;
    assert service.serviceConfig.ExecStart == "${rex.package}/bin/rex server run" && service.serviceConfig.Restart == "always";
      !(units ? rex);
  credential = id: consumers: lib.all (name: lib.elem "${id}:${sanctum.credentialDirectory}/${id}" units.${name}.serviceConfig.LoadCredentialEncrypted) consumers;
in
  assert !media.enable || ownership;
  assert !media.enable || !media.trackfs.enable || music;
  assert enabled "tai-music-fetch" == (layout.downloaders != []);
  assert layout.downloaders == [] || fetch;
  assert !media.enable || provider == null || (guardedSearchers && guardedDownloaders);
  assert !media.enable || !media.browsec.enable || routing;
  assert !sanctum.updaterr.enable || !media.enable || updaterr;
  assert !media.enable || !media.backup.enable || config.services.restic.backups.tai-media.repository == "${media.backup.mountPoint}/tai-media";
  assert !media.enable || !media.unpackerr.enable || units.unpackerr.serviceConfig.LoadCredential == layout.xmlCredentials layout.libraries;
  assert !media.enable || !media.recyclarr.enable || units.recyclarr.serviceConfig.LoadCredential == layout.xmlCredentials layout.videos;
  assert !media.enable
  || !media.report.enable
  || units.tai-media-report.environment.TELEGRAM_ENABLED
  == (
    if media.report.telegram
    then "1"
    else "0"
  );
  assert lib.all guarded (lib.filter enabled ["navidrome" "trackfs" "tai-media-keys" "jellystat" "scrutiny" "scrutiny-collector" "uptime-kuma" "tai-beets" "tai-media-report"]);
  assert lib.all lib.id (lib.mapAttrsToList credential sanctum.generatedCredentials);
  assert sanctum.generatedCredentials == {} || "/var/lib/${units.tai-media-keys.serviceConfig.StateDirectory}" == sanctum.credentialDirectory;
  assert !(enabled "tai-yandex-music") || units.tai-yandex-music.serviceConfig.LoadCredentialEncrypted == ["yandex-music:${sanctum.credentialDirectory}/yandex-music"];
  assert !sanctum.navidrome.enable || config.services.navidrome.settings.Address == "127.0.0.1";
  assert !(published "navidrome") || (tls "navidrome" && lib.hasInfix "if (!-f /run/navidrome-public/ready) { return 503; }" navidrome.locations."/".extraConfig);
  assert !(published "feishin") || tls "feishin";
  assert !sanctum.feishin.enable || !(published "navidrome") || config.services.feishin.settings.SERVER_URL == sanctum.services.navidrome.url;
  assert !sanctum.scrutiny.enable || config.services.scrutiny.settings.web.listen.host == "127.0.0.1";
  assert !sanctum.uptime-kuma.enable || config.services.uptime-kuma.settings.HOST == "127.0.0.1";
  assert !sanctum.jellystat.enable || units.jellystat.environment.JS_LISTEN_IP == "127.0.0.1";
  assert !config.services.tailscale.enable || lib.elem "--accept-dns=false" config.services.tailscale.extraSetFlags;
  assert lib.all (name: !sanctum.${name}.enable || builtins.hasAttr name config.sops.secrets) ["croc" "microbin" "vaultwarden"];
  assert !config.services.xray.enable && !(config.sops.secrets ? xray);
  assert config.sops.age.keyFile == "${config.users.users.${operator}.home}/.config/sops/age/keys.txt";
  assert lib.elem pkgs.ghostty.terminfo config.environment.systemPackages;
  assert !rex.enable || personal;
  assert config.security.sudo.wheelNeedsPassword;
  assert !config.services.tailscale.enable || lib.elem "--ssh=false" config.services.tailscale.extraSetFlags;
  assert config.users.users.${operator}.openssh.authorizedKeys.keys != [];
  assert deploy.user == "deploy" && deploy.user != operator && !deploy.passwordlessSudo;
  assert deploy.enable || (lib.elem deploy.user config.services.openssh.settings.DenyUsers && !(config.users.users ? deploy));
  assert !deploy.enable || (account.hashedPassword == "!" && account.openssh.authorizedKeys.keys == deploy.authorizedKeys);
  assert lib.sort builtins.lessThan (lib.concatMap (rule: rule.users) passwordless) == lib.optional deploy.enable deploy.user ++ ["operator"];
  assert lib.all (rule: rule.users != ["operator"] || lib.all (cmd: builtins.match "/run/current-system/sw/bin/(systemctl (start|stop|restart)|journalctl --no-pager -u) [a-z0-9-]+[.](service|socket)" cmd.command != null) rule.commands) passwordless;
  assert lib.all (rule: rule.groups == [] && rule.runAs == "root" && lib.all (cmd: cmd.command != "ALL" && lib.elem "NOSETENV" cmd.options) rule.commands) passwordless; true
