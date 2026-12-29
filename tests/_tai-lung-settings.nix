{
  self,
  inputs,
  valid,
  lib,
  pkgs,
}: let
  node = self.nixosConfigurations.tai-lung;
  bindings = (import ../hosts/_secrets.nix).tai-lung;
  provider = bindings.pecunia.fetch.PROVERKACHEKA_TOKEN;
  intake = role: let
    unit = "pecunia-${role}";
    service = node.config.systemd.services.${unit}.serviceConfig;
    credentials = lib.mapAttrsToList (id: key: let
      secret = node.config.sops.secrets.${key};
    in
      assert secret.restartUnits == ["${unit}.service"]; "${id}:${secret.path}")
    bindings.pecunia.${role};
  in
    service.User == unit && service.LoadCredential == credentials;
  deploy = self.deploy.nodes.tai-lung or null;
  inherit (node.config.sanctum.pecunia) api;
  publication = node.config.systemd.services.pecunia-https or null;
  expected = node.config.features.mesh.link.privateHttps {
    name = "Pecunia";
    port = api.tailnetPort;
    url = "http://127.0.0.1:${toString api.port}";
    unit = "pecunia-api.service";
  };
  target = node.config.features.deploy-rs.server;
  deployment = config:
    import ../hosts/tai-lung/_node.nix {
      inherit inputs;
      node = node // {inherit config;};
    };
  server = import ./_tai-lung-fixture.nix {inherit self lib;};
  extend = module: (server.extendModules {modules = [module];}).config;
  inherit (lib) mkForce;
  fixture = overrides:
    extend (lib.recursiveUpdate {
        services.openssh = {
          enable = mkForce true;
          listenAddresses = mkForce [];
          openFirewall = mkForce true;
        };
        sanctum.nginx = {
          enable = mkForce true;
          sshOverTls.enable = mkForce true;
        };
      }
      overrides);
  reduced = fixture {
    features.deploy-rs.server.authorizedKeys = mkForce [];
    users.users.operator.openssh.authorizedKeys.keys = mkForce [];
    sanctum.media.enable = mkForce false;
    sanctum.homepage.overview.mediaWidgets = mkForce true;
    services.minecraft-servers.enable = mkForce false;
    services.tailscale.enable = mkForce false;
    services.openssh.ports = mkForce [2202];
    sanctum.nginx.sshOverTls.plainSsh = mkForce false;
  };
  custom = fixture {
    features.user-account.name = mkForce "fixture";
    networking.hostName = mkForce "fixture-tail";
    features.deploy-rs.server = {
      authorizedKeys = mkForce [(lib.removeSuffix "\n" (builtins.readFile "${pkgs.path}/nixos/tests/initrd-network-ssh/id_ed25519.pub"))];
      lanNetworks = mkForce ["192.168.42.0/24"];
    };
    users.users.fixture.home = mkForce "/srv/operator";
    users.users.operator.openssh.authorizedKeys.keys = mkForce [(lib.removeSuffix "\n" (builtins.readFile "${pkgs.path}/nixos/tests/initrd-network-ssh/ssh_host_ed25519_key.pub"))];
    services.openssh.ports = mkForce [2222];
    services.minecraft-servers = {
      enable = mkForce true;
      openFirewall = mkForce true;
      servers.minecraft-server = {
        enable = mkForce true;
        serverProperties.server-port = mkForce 25575;
      };
    };
    services.tailscale = {
      enable = mkForce true;
      interfaceName = mkForce "tail-test";
      openFirewall = mkForce false;
    };
    services.flaresolverr.enable = mkForce true;
    sanctum = {
      domain = mkForce "example.org";
      homepage.overview.mediaWidgets = mkForce true;
      nginx.httpsPort = mkForce 9443;
      nginx.sshOverTls.plainSsh = mkForce true;
      skinem.enable = mkForce true;
      skinem.domain = mkForce "bill.example.org";
      media.enable = mkForce true;
      media.browsec.enable = mkForce true;
      updaterr.enable = mkForce true;
      jellystat.enable = mkForce true;
      media.yandexMusic.enable = mkForce false;
      media.trackfs.enable = mkForce false;
      navidrome.enable = mkForce false;
    };
    nixflix.radarr.config.hostConfig.port = mkForce 18787;
  };
  dashboard = cfg: group: lib.mergeAttrsList (lib.concatMap (entry: entry.${group} or []) cfg.services.homepage-dashboard.services);
  releases = (dashboard custom "Calendar")."Release calendar".widget.integrations;
  music = maxAlbums: maxTracks:
    extend {
      sanctum.media = {
        enable = mkForce true;
        browsec.enable = mkForce true;
        backup.enable = mkForce true;
        prowlarr.indexers.fixture = ["Test Indexer"];
        yandexMusic.enable = mkForce true;
        musicFetch = {
          enable = mkForce true;
          maxAlbums = mkForce maxAlbums;
          maxTracks = mkForce maxTracks;
          albumIndexers = mkForce (lib.optional (maxAlbums > 0) "fixture");
        };
      };
    };
  both = music 1 2;
  albumNames = config: (builtins.fromJSON config.systemd.services.tai-music-fetch.environment.MUSIC_FETCH_CONFIG.text).indexers;
  proxyProfile = pkgs.writeText "prowlarr-preferences.json" (builtins.toJSON {
    implementation = "FlareSolverr";
    indexers = ["video" "alpha"];
  });
  selectIndexers = albums: proxy:
    extend {
      sanctum.media = {
        prowlarr.indexers = mkForce {
          alpha = ["First" "Alias"];
          beta = ["Second"];
          video = ["Video only"];
        };
        prowlarr.flareSolverrIndexers = mkForce proxy;
        musicFetch.albumIndexers = mkForce albums;
      };
    };
  rejected = cfg: message: lib.any (a: !a.assertion && a.message == message) cfg.assertions;
  selected = selectIndexers ["beta" "alpha"] ["video" "alpha"];
  downloaders = maxAlbums: maxTracks: let
    cfg = music maxAlbums maxTracks;
    inherit (cfg.systemd) services;
    active = name: services.${name}.enable or false;
    check = name: expected:
      active name
      == expected
      && (cfg.users.users ? ${name}) == expected
      && lib.elem name cfg.services.browsec-headless.tun.users == expected;
    clients = cfg.sanctum.tcpPorts;
    requested = maxAlbums + maxTracks > 0;
  in
    assert valid cfg;
    assert check "tai-albums" (maxAlbums > 0) && check "tai-soul" (maxTracks > 0);
    assert active "tai-music-fetch" == requested;
    assert (clients ? "musicFetch.qbittorrent") == (maxAlbums > 0);
    assert (clients ? "musicFetch.soulseek") == (maxTracks > 0);
    assert (cfg.sanctum.generatedCredentials ? music-fetch) == requested;
    assert lib.all (name: !active name || cfg.systemd.units."${name}.service".text == both.systemd.units."${name}.service".text) ["tai-albums" "tai-soul"];
    assert !requested || (services.tai-music-fetch.serviceConfig.LoadCredential != []) == (maxAlbums > 0);
    assert lib.hasInfix "tai-albums" cfg.services.restic.backups.tai-media.dynamicFilesFrom == (maxAlbums > 0);
      builtins.seq cfg.system.build.toplevel.drvPath true;
  moved = import ../hosts/tai-lung/_media-storage.nix {
    volumes = {
      media = "/data/music";
      backups = "/data/copies";
    };
  };
  contract = cfg: let
    inherit (cfg) networking services sanctum;
    inherit (networking.firewall) allowedTCPPorts trustedInterfaces;
    enabled = name: cfg.systemd.services.${name}.enable or false;
    exists = name: sanctum.services.${name}.enable or false;
    inherit (cfg.features.user-account) name;
  in
    assert cfg.services.btrfs.autoScrub.fileSystems == [cfg.sanctum.media.mediaDir];
    assert cfg.hardware.bluetooth.enable && !cfg.hardware.bluetooth.powerOnBoot;
    assert cfg.features.rex-session.user == name && sanctum.terminalUser == "operator";
    assert cfg.systemd.services.ttyd.serviceConfig.User == "operator" && sanctum.ttyd.username == "operator";
    assert cfg.users.users.operator.extraGroups == [] && cfg.users.users.operator.hashedPassword == "!";
    assert lib.hasInfix "systemctl restart nginx.service" cfg.security.sudo.configFile;
    assert lib.hasInfix "journalctl --no-pager -u homepage-dashboard.service" cfg.security.sudo.configFile;
    assert lib.hasInfix "systemctl restart radarr.service" cfg.security.sudo.configFile == sanctum.media.enable;
    assert !lib.hasInfix "systemctl restart sshd.service" cfg.security.sudo.configFile;
    assert valid cfg;
    assert lib.elem services.tailscale.interfaceName trustedInterfaces == services.tailscale.enable;
    assert (cfg.features.mesh.link != null) == services.tailscale.enable;
    assert !services.tailscale.enable || (cfg.features.mesh.link.interface == services.tailscale.interfaceName && cfg.features.mesh.link.endpoint == networking.hostName);
    assert lib.elem services.tailscale.port networking.firewall.allowedUDPPorts == (services.tailscale.enable && services.tailscale.openFirewall);
    assert lib.all (port: lib.elem port allowedTCPPorts) services.openssh.ports;
    assert lib.all (service: exists service == sanctum.media.enable) ["jellyfin" "qbittorrent" "radarr" "updaterr"];
    assert lib.all (unit: enabled unit == sanctum.media.enable) ["jellyfin" "radarr" "flaresolverr" "browsec-guard" "updaterr" "jellystat"];
    assert lib.all (name: enabled name == sanctum.${name}.enable) ["scrutiny" "uptime-kuma" "vaultwarden"];
    assert lib.all (unit: !(enabled unit)) ["tai-music-fetch" "tai-albums" "tai-soul" "trackfs" "navidrome"];
      builtins.seq cfg.system.build.toplevel.drvPath true;
in
  assert import ./_media-bypass.nix {inherit lib extend valid;};
  assert import ./_tai-lung-accounts.nix {inherit lib node custom reduced extend;};
  assert import ./_tai-lung-server.nix {inherit node lib deployment extend custom reduced;};
  assert albumNames selected == ["Second" "First" "Alias"];
  assert moved.services.btrfs.autoScrub.fileSystems == ["/data/music"];
  assert moved.sanctum.media.mediaDir == "/data/music" && moved.sanctum.media.backup.mountPoint == "/data/copies";
  assert lib.any (lib.hasSuffix " ${proxyProfile}") selected.systemd.services.prowlarr.serviceConfig.ExecStartPre;
  assert rejected (selectIndexers ["unknown"] []) "musicFetch.albumIndexers: unknown Prowlarr indexers: unknown";
  assert rejected (selectIndexers [] ["alpha" "alpha"]) "prowlarr.flareSolverrIndexers: duplicate Prowlarr indexer";
  assert !lib.hasInfix "prowlarr-preferences.json" (extend {services.flaresolverr.enable = mkForce false;}).systemd.units."prowlarr.service".text;
  assert custom.sanctum.skinem.secrets.PROVERKACHEKA_TOKEN == provider;
  assert custom.sanctum.skinem.secrets.TELEGRAM_BOT_TOKEN != bindings.pecunia.bot.TELEGRAM_BOT_TOKEN;
  assert lib.elem "PROVERKACHEKA_TOKEN:${custom.sops.secrets.${provider}.path}" custom.systemd.services.skinem-server.serviceConfig.LoadCredential;
  assert !(node.config.systemd.services.pecunia.serviceConfig ? LoadCredential);
  assert intake "api" && intake "bot";
  assert node.config.systemd.services.pecunia-api.serviceConfig.IPAddressDeny == "any";
  assert lib.hasSuffix " serve --https=9444 http://127.0.0.1:5018" server.config.systemd.services.pecunia-https.serviceConfig.ExecStart;
  assert (publication != null) == (api.enable && api.tailnetPort != null);
  assert publication
  == null
  || (publication.enable
    && (
      if expected ? script
      then publication.script == expected.script
      else publication.serviceConfig.ExecStart == expected.serviceConfig.ExecStart
    ));
  assert !(reduced.systemd.services ? pecunia-https);
  assert !lib.elem api.port node.config.networking.firewall.allowedTCPPorts;
  assert deploy.hostname == (node.config.features.mesh.link.endpoint or node.config.networking.hostName) && deploy.profiles.system.user == "root";
  assert deploy.interactiveSudo == !target.enable;
  assert (deployment reduced).sshUser == reduced.features.user-account.name;
  assert lib.elem "~/.ssh/server" (deployment reduced).sshOpts;
  assert (deployment custom).hostname == "fixture-tail" && (deployment custom).sshUser == target.user;
  assert !(deployment custom).interactiveSudo && lib.elem "~/.ssh/tai-lung-deploy" (deployment custom).sshOpts;
  assert lib.take 2 (deployment custom).sshOpts == ["-p" "2222"];
  assert lib.hasInfix "AllowUsers deploy@192.168.42.0/24 deploy@100.64.0.0/10 deploy@fd7a:115c:a1e0::/48" custom.services.openssh.extraConfig;
  assert lib.hasInfix "AllowUsers operator@192.168.42.0/24 operator@100.64.0.0/10 operator@fd7a:115c:a1e0::/48" custom.services.openssh.extraConfig;
  assert custom.sanctum.services.ttyd.allowedNetworks == ["192.168.42.0/24" "100.64.0.0/10" "fd7a:115c:a1e0::/48"];
  assert reduced.sanctum.services.ttyd.allowedNetworks == target.lanNetworks;
  assert lib.elem "operator" reduced.services.openssh.settings.DenyUsers;
  assert custom.services.openssh.settings.DenyUsers == null;
  assert lib.elem "git" reduced.services.openssh.settings.DenyUsers;
  assert lib.hasInfix "AllowUsers git@100.64.0.0/10 git@fd7a:115c:a1e0::/48" custom.services.openssh.extraConfig;
  assert lib.hasInfix "ForceCommand git-only" custom.services.openssh.extraConfig;
  assert custom.users.users.git.isSystemUser && custom.users.users.git.extraGroups == [];
  assert custom.users.users.git.home == "/var/lib/git";
  assert custom.systemd.services.sanctum-git-init.serviceConfig.User == "git";
  assert lib.hasInfix "AuthorizedKeysFile /etc/ssh/authorized_keys.d/%u" custom.services.openssh.extraConfig;
  assert lib.hasInfix "activate-rs$ ^(activate|wait|revoke)" custom.security.sudo.configFile;
  assert lib.hasInfix "rm ^/tmp/deploy-rs-canary-" custom.security.sudo.configFile;
  assert (deployment reduced).interactiveSudo && !(reduced.users.users ? deploy);
  assert contract custom && contract reduced;
  assert downloaders 0 2 && downloaders 1 0 && downloaders 0 0;
  assert custom.sanctum.nginx.sshOverTls.sshPort == 2222;
  assert lib.all (port: lib.elem port custom.networking.firewall.allowedTCPPorts) [2222 25575 9443];
  assert lib.intersectLists [22 443 25565] custom.networking.firewall.allowedTCPPorts == [];
  assert !lib.elem "tailscale0" custom.networking.firewall.trustedInterfaces;
  assert !lib.elem 25565 reduced.networking.firewall.allowedTCPPorts;
  assert custom.systemd.services.updaterr.environment.RADARR_URL == "http://127.0.0.1:18787";
  assert lib.all (name: custom.sanctum.services.${name}.allowedNetworks == custom.sanctum.services.ttyd.allowedNetworks) ["homepage" "updaterr"];
  assert custom.systemd.services.homepage-dashboard.environment.HOSTNAME == "127.0.0.1";
  assert (dashboard custom "Glances")."Media disk".widget.metric == "fs:${custom.sanctum.media.mediaDir}";
  assert (dashboard custom "Library").radarr.widget.url == "http://127.0.0.1:18787";
  assert (dashboard custom "Library").radarr.widget.key == "{{HOMEPAGE_FILE_RADARR_KEY}}";
  assert lib.all (item: (dashboard custom item.service_group).${item.service_name}.widget.type == item.type) releases;
  assert map (item: item.type) releases == ["sonarr" "radarr"];
  assert lib.elem "RADARR_KEY:${custom.sops.secrets."homepage/RADARR_KEY".path}" custom.systemd.services.homepage-dashboard.serviceConfig.LoadCredential;
  assert custom.sops.secrets."homepage/RADARR_KEY".restartUnits == ["homepage-dashboard.service"];
  assert (dashboard reduced "Calendar") == {};
  assert !lib.any (lib.hasPrefix "homepage/") (builtins.attrNames reduced.sops.secrets);
  assert custom.sanctum.services.radarr.url == "https://radarr.example.org:9443";
  assert custom.sanctum.services.skinem.url == "https://bill.example.org:9443";
  assert custom.sanctum.skinem.environment.TELEGRAM_LOGIN_REDIRECT_URI == "https://bill.example.org:9443/";
  assert !custom.sanctum.feishin.enable && !reduced.sanctum.feishin.enable;
  assert reduced.sanctum.media.requiredPaths == [];
  assert (reduced.systemd.services ? tai-media-keys) == (reduced.sanctum.generatedCredentials != {});
  assert (reduced.systemd.services.tai-media-keys.unitConfig.ConditionPathExists or []) == [];
  assert !(reduced.sops.secrets ? "browsec/credentials");
    pkgs.runCommand "tai-lung-settings" {} "touch $out"
