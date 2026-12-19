{
  inputs,
  self,
  sanctumServiceNames,
  ...
}: {
  perSystem = {
    pkgs,
    system,
    ...
  }: let
    lib = inputs.nixpkgs.lib;
    nixosSystem = inputs.nixpkgs.lib.nixosSystem;
    stateVersion = {
      boot.isContainer = true;
      nixpkgs.config.allowUnfree = true;
      system.stateVersion = "25.11";
    };
    evaluate = module:
      nixosSystem {
        inherit system;
        modules = [module stateVersion];
      };
    evaluationCheck = name: module:
      builtins.seq (evaluate module).config.system.build.toplevel.drvPath (
        pkgs.runCommand "nixos-module-${name}" {} "touch $out"
      );
    hostEvaluationCheck = name: host:
      builtins.seq host.config.system.build.toplevel.drvPath (
        pkgs.runCommand "nixos-host-${name}" {} "touch $out"
      );
    sanctumLeaves = lib.genAttrs (map (name: "sanctum-${name}") sanctumServiceNames) (name: self.nixosModules.${name});
    leaves =
      sanctumLeaves
      // {
        inherit
          (self.nixosModules)
          preferences
          user-environment
          desktop-session
          display-mirror
          deploy-rs-server
          deploy-rs-initiator
          gtk
          intel
          net
          nix
          pipewire
          rex
          rex-session
          solaar
          vm
          wsl
          zen-browser
          browsec
          apps
          wireguard
          sanctum-core
          sanctum-media
          sanctum-media-browsec
          ;
      };
    aggregates = {
      base = self.nixosModules.base;
      general = self.nixosModules.general;
      desktop = self.nixosModules.desktop;
      deploy-rs = self.nixosModules.deploy-rs;
      sanctum = self.nixosModules.sanctum;
    };
    hostModules = lib.concatMap (name: [name "${name}-configuration" "${name}-hardware"]) (builtins.attrNames self.nixosConfigurations);
    coveredModules = builtins.attrNames (leaves // aggregates) ++ hostModules;
    exportedModules = builtins.attrNames self.nixosModules;
    untested = lib.subtractLists coveredModules exportedModules;
    missing = lib.subtractLists exportedModules coveredModules;
    inventory = assert lib.assertMsg (untested == []) "Register untested nixosModules in tests/nixos-modules.nix or Sanctum's serviceNames in nixos/features/sanctum/default.nix: ${lib.concatStringsSep ", " untested}";
    assert lib.assertMsg (missing == []) "Missing nixosModules exports: ${lib.concatStringsSep ", " missing}";
      pkgs.runCommand "nixos-inventory" {} "touch $out";
    secretFixture.sops = {
      defaultSopsFile = ../hosts/tai-lung/secrets/secrets.yaml;
      age.keyFile = "/tmp/age-key.txt";
    };
    sanctumFixtures = {
      croc = secretFixture;
      microbin = secretFixture;
      ttyd = secretFixture // {users.users.server.isNormalUser = true;};
      vaultwarden = secretFixture;
    };
    enableSanctum = moduleName: module: let
      name = lib.removePrefix "sanctum-" moduleName;
    in {
      imports = [module (sanctumFixtures.${name} or {})];
      sanctum.${name}.enable = true;
    };
    enabledLeaves =
      lib.mapAttrs enableSanctum sanctumLeaves
      // {
        rex = {
          imports = [self.nixosModules.rex];
          services.rex.enable = true;
        };
        rex-session = {
          imports = [self.nixosModules.rex-session];
          features.rex-session = {
            enable = true;
            user = "operator";
          };
          users.users.operator.isNormalUser = true;
        };
        sanctum-media = {
          imports = [self.nixosModules.sanctum-media ./_media-fixture.nix];
        };
        sanctum-media-browsec = {
          imports = [self.nixosModules.sanctum-media-browsec ./_media-fixture.nix];
          sanctum.media.browsec.enable = true;
          services.browsec-headless = {
            country = "de";
            auth.sourceCountry = "ru";
          };
        };
        sanctum-skinem-credentials = {
          imports = [self.nixosModules.sanctum-skinem];
          sanctum.skinem = {
            enable = true;
            localDatabase = false;
            secrets.DATABASE_URL = "skinem/database-url";
          };
          sops.defaultSopsFile = ../hosts/tai-lung/secrets/secrets.yaml;
          sops.age.keyFile = "/tmp/test-age-key";
        };
        vm-admin = {
          imports = [self.nixosModules.vm];
          features.vm.adminUser = "operator";
          users.users.operator.isNormalUser = true;
        };
        deploy-rs-server = {
          imports = [self.nixosModules.deploy-rs-server];
          features.deploy-rs.server = {
            enable = true;
            user = "operator";
          };
          users.users.operator.isNormalUser = true;
        };
        deploy-rs-initiator = {
          imports = [self.nixosModules.deploy-rs-initiator];
          features.deploy-rs.initiator.enable = true;
        };
        display-mirror = {
          imports = [self.nixosModules.display-mirror];
          features.display-mirror.enable = true;
        };
      };
    hostsForSystem = lib.filterAttrs (_: host: host.pkgs.stdenv.hostPlatform.system == system) self.nixosConfigurations;
    taiLung = self.nixosConfigurations.tai-lung.config;
    isTaiLungSystem = self.nixosConfigurations.tai-lung.pkgs.stdenv.hostPlatform.system == system;
    gru = self.nixosConfigurations.gru.config;
    deployPackage = inputs.deploy-rs.packages.${system}.default;
    rex = self.packages.${system}.rex;
    rexUnit = taiLung.systemd.user.services.rex;
    browsec = taiLung.services.browsec-headless;
    browsecUnit = taiLung.systemd.services.browsec-headless;
    browsecSecret = taiLung.sops.secrets."browsec/credentials";
    browsecProfile = inputs.browsec-headless.packages.${system}.desktop-profile;
    guard = taiLung.systemd.services.browsec-guard;
    updaterr = taiLung.systemd.services.updaterr;
    musicHost = taiLung.services.nginx.virtualHosts."navidrome.ssmirnovd.online";
    feishinHost = taiLung.services.nginx.virtualHosts."music.ssmirnovd.online";
    searchers = ["radarr" "sonarr" "lidarr" "prowlarr" "bazarr" "seerr"];
    hasPasswordlessSudo = lib.any (rule:
      lib.any (command: lib.elem "NOPASSWD" (command.options or [])) rule.commands)
    taiLung.security.sudo.extraRules;
    state = "/var/lib/sanctum-media";
    mediaDaemons = ["bazarr" "jellyfin" "lidarr" "prowlarr" "qbittorrent" "radarr" "seerr" "sonarr"];
    persistentPaths = {
      bazarr = taiLung.services.bazarr.dataDir;
      jellyfin = taiLung.nixflix.jellyfin.dataDir;
      lidarr = taiLung.nixflix.lidarr.dataDir;
      prowlarr = taiLung.nixflix.prowlarr.dataDir;
      qbittorrent = taiLung.services.qbittorrent.profileDir;
      radarr = taiLung.nixflix.radarr.dataDir;
      seerr = taiLung.systemd.services.seerr.environment.CONFIG_DIRECTORY;
      sonarr = taiLung.nixflix.sonarr.dataDir;
    };
    expectedPaths = lib.genAttrs mediaDaemons (name: "${state}/${name}") // {jellyfin = "${state}/jellyfin/data";};
    mediaWrites = {
      lidarr = ["/srv/media"];
      sonarr = ["/srv/media"];
      radarr = ["/srv/media"];
      qbittorrent = ["/srv/media/downloads/torrent"];
      bazarr = ["/srv/media/tv" "/srv/media/movies"];
      jellyfin = ["/srv/jellyfin"];
    };
    gruBrowsec = let
      client = gru.services.browsec-headless;
      user = gru.preferences.user.name;
      secret = gru.sops.secrets."browsec/credentials";
      units = gru.systemd.services;
      daemon = units.browsec-headless.serviceConfig;
      policy = units.browsec-policy.serviceConfig;
      ports = [client.socks.port 14081 14082];
    in
      assert client.enable && client.desktop.enable && client.desktop.user == user;
      assert client.country == "best" && client.profile == "${browsecProfile}/app.asar";
      assert client.controlGroup == "browsec-desktop" && lib.elem client.controlGroup gru.users.users.${user}.extraGroups;
      assert client.auth.autoLogin && client.auth.autoRelogin && client.auth.sourceCountry == "ru";
      assert secret.owner == "root" && secret.mode == "0400" && secret.restartUnits == ["browsec-headless.service"];
      assert client.auth.credentialsFile == secret.path && daemon.LoadCredential == "browsec.json:${secret.path}";
      assert daemon.User == "browsec-headless" && lib.hasInfix "--desktop-user ${user}" daemon.ExecStart;
      assert policy.User == user && policy.CapabilityBoundingSet == "" && policy.ProtectHome == "tmpfs";
      assert units.browsec-dns.serviceConfig.CapabilityBoundingSet == "";
      assert units.browsec-desktop-guard.serviceConfig.CapabilityBoundingSet == ["CAP_NET_ADMIN"];
      assert client.socks.address == "127.0.0.1" && lib.intersectLists ports (gru.networking.firewall.allowedTCPPorts ++ gru.networking.firewall.allowedUDPPorts) == [];
      assert gru.services.tailscale.enable && gru.features.deploy-rs.initiator.enable && gru.networking.networkmanager.enable;
      assert !(units ? browsec-tun) && !(gru.security.wrappers ? browsec-browbox);
      assert lib.elem client.package gru.environment.systemPackages && !lib.elem self.packages.${system}.browsec gru.environment.systemPackages;
        pkgs.runCommand "gru-browsec" {} ''
          test -x ${lib.getExe client.package}
          test -s ${client.profile}
          test -f ${gru.environment.etc."browsec-desktop.json".source}
          touch "$out"
        '';
    taiLungInvariants = assert persistentPaths == expectedPaths;
    assert taiLung.nixflix.jellyfin.configDir == "${state}/jellyfin/config" && taiLung.nixflix.jellyfin.cacheDir == "${state}/jellyfin/cache";
    assert !taiLung.sanctum.media.configureApplications;
    assert !(lib.hasInfix "/srv/qbittorrent" taiLung.systemd.units."nixflix-setup-dirs.service".text);
    assert taiLung.users.groups.media.gid == 987 && taiLung.boot.kernel.sysctl."fs.protected_hardlinks" == 1;
    assert lib.all (name: lib.hasInfix "ConditionPathExists=${state}/.enabled" taiLung.systemd.units."${name}.service".text) (mediaDaemons ++ ["nixflix-setup-dirs"]);
    assert lib.all (name: !lib.hasInfix "/run/secrets/media/" taiLung.systemd.units."${name}.service".text) mediaDaemons;
    assert !taiLung.nixflix.downloadarr.enable;
    assert lib.hasInfix "jellyfin-index.html" taiLung.systemd.units."jellyfin.service".text == lib.elem "jellyfin" taiLung.sanctum.media.preferences.applications;
    assert taiLung.services.navidrome.settings.Address == "127.0.0.1";
    assert musicHost.forceSSL && musicHost.enableACME && musicHost.locations."/".proxyPass == "http://127.0.0.1:4533";
    assert lib.hasInfix "if (!-f /run/navidrome-public/ready) { return 503; }" musicHost.locations."/".extraConfig;
    assert taiLung.services.feishin.settings.SERVER_URL == "https://navidrome.ssmirnovd.online";
    assert feishinHost.forceSSL && feishinHost.enableACME && feishinHost.locations."/".proxyPass == "http://127.0.0.1:4534";
    assert taiLung.sanctum.services.feishin.allowedNetworks == [];
    assert taiLung.services.scrutiny.settings.web.listen.host == "127.0.0.1";
    assert taiLung.services.uptime-kuma.settings.HOST == "127.0.0.1";
    assert taiLung.systemd.services.jellystat.environment.JS_LISTEN_IP == "127.0.0.1";
    assert taiLung.systemd.services.tai-media-report.environment.TELEGRAM_ENABLED == "0";
    assert !(taiLung.systemd.services ? tai-fetch-key);
    assert lib.all (
      name: let
        service = taiLung.systemd.services.${name};
      in
        service.environment.MUSIC_FETCH_CONFIG
        == taiLung.systemd.services.tai-music-fetch.environment.MUSIC_FETCH_CONFIG
        && service.serviceConfig.LoadCredentialEncrypted == ["music-fetch:/var/lib/tai-media-keys/music-fetch"]
        && lib.elem "tai-media-keys.service" service.requires
    ) ["tai-music-fetch" "tai-albums" "tai-soul"];
    assert taiLung.systemd.services.jellystat.serviceConfig.LoadCredentialEncrypted == ["jwt:/var/lib/tai-media-keys/jwt"];
    assert taiLung.systemd.services.scrutiny.serviceConfig.LoadCredentialEncrypted == ["scrutiny:/var/lib/tai-media-keys/scrutiny"];
    assert taiLung.systemd.services.restic-backups-tai-media.serviceConfig.LoadCredentialEncrypted == ["restic:/var/lib/tai-media-keys/restic"];
    assert lib.all (name: lib.elem "${state}/.enabled" (lib.toList taiLung.systemd.services.${name}.unitConfig.ConditionPathExists)) [
      "navidrome"
      "trackfs"
      "tai-media-keys"
      "jellystat"
      "scrutiny"
      "scrutiny-collector"
      "uptime-kuma"
      "tai-beets"
      "tai-media-report"
    ];
    assert taiLung.services.restic.backups.tai-media.repository == "/srv/backups/tai-media";
    assert lib.length taiLung.systemd.services.unpackerr.serviceConfig.LoadCredential == 3;
    assert lib.length taiLung.systemd.services.recyclarr.serviceConfig.LoadCredential == 2;
    assert lib.all (name: let
      unit = taiLung.systemd.services.${name};
    in
      lib.elem "trackfs.service" unit.wants && !(lib.elem "trackfs.service" unit.bindsTo) && !(lib.elem "trackfs.service" unit.partOf)) ["jellyfin" "lidarr"];
    assert lib.elem (builtins.toJSON "-/run/trackfs/ready/CUE Albums:/srv/media/music/CUE Albums") taiLung.systemd.services.lidarr.serviceConfig.BindReadOnlyPaths;
    assert lib.elem (builtins.toJSON "-/run/trackfs/ready/Metallica/72 Seasons:/srv/media/music/Metallica/72 Seasons") taiLung.systemd.services.lidarr.serviceConfig.BindReadOnlyPaths;
    assert !(lib.elem "-/run/trackfs/ready:/srv/media/music" taiLung.systemd.services.lidarr.serviceConfig.BindReadOnlyPaths);
    assert lib.elem "-/run/trackfs/ready:/srv/media/music" taiLung.systemd.services.jellyfin.serviceConfig.BindReadOnlyPaths;
    assert lib.hasInfix "/srv/media/music /srv/media/downloads/torrent/music /run/trackfs/view --allow-other" taiLung.systemd.services.trackfs.serviceConfig.ExecStart;
    assert lib.elem "--accept-dns=false" taiLung.services.tailscale.extraSetFlags;
    assert lib.all (name: lib.hasInfix "apply.py ${name} ${state}/${name} " taiLung.systemd.units."${name}.service".text) ["jellyfin" "lidarr" "sonarr" "radarr" "bazarr" "seerr" "prowlarr"];
    assert taiLung.sanctum.updaterr.enable && taiLung.sanctum.services.updaterr.allowedNetworks == ["100.64.0.0/10"];
    assert updaterr.environment.RADARR_URL == "http://127.0.0.1:7878" && updaterr.environment.SONARR_URL == "http://127.0.0.1:8989";
    assert updaterr.environment.QBIT_URL == "http://127.0.0.1:8888" && !(updaterr.environment ? QBIT_PASSWORD);
    assert updaterr.serviceConfig.LoadCredential == ["radarr.xml:${state}/radarr/config.xml" "sonarr.xml:${state}/sonarr/config.xml"];
    assert updaterr.serviceConfig.LoadCredentialEncrypted == ["updaterr-qbit:${state}/.updaterr-qbit.cred"];
    assert updaterr.serviceConfig.ReadWritePaths == ["/srv/media/downloads/torrent/updaterr" "/srv/media/movies" "/srv/media/tv"];
    assert lib.elem "${state}/.enabled" updaterr.unitConfig.ConditionPathExists;
    assert taiLung.systemd.services.qbittorrent.serviceConfig.LoadCredential == ["webui:${state}/.qbittorrent-webui"];
    assert lib.all (name: let
      unit = taiLung.systemd.services.${name}.serviceConfig;
    in
      unit.ProtectSystem
      == "strict"
      && lib.toList unit.ReadWritePaths == ["${state}/${name}"] ++ (mediaWrites.${name} or [])
      && lib.elem "-/srv/qbittorrent" unit.InaccessiblePaths
      && lib.elem "-/srv/media/torrent" unit.InaccessiblePaths
      && (unit.IPAddressAllow or []) == []
      && (unit.IPAddressDeny or []) == [])
    mediaDaemons;
    assert taiLung.services.qbittorrent.serverConfig == {} && taiLung.services.qbittorrent.configFile == null;
    assert !lib.any (lib.hasPrefix "media/") (builtins.attrNames taiLung.sops.secrets);
    assert lib.all (name: builtins.hasAttr name taiLung.sops.secrets) [
      "croc"
      "microbin"
      "vaultwarden"
    ];
    assert !taiLung.services.xray.enable && !(taiLung.sops.secrets ? xray);
    assert browsec.enable && browsec.tun.enable && browsec.tun.mode == "split";
    assert browsec.country == "de";
    assert browsec.tun.users == searchers ++ ["tai-albums" "tai-soul"] && browsec.tun.routing.default == "proxy";
    assert map (rule: rule.ipCidr) browsec.tun.routing.direct == [["10.0.0.0/8" "172.16.0.0/12" "192.168.0.0/16" "fc00::/7"]];
    assert browsec.profile == "${browsecProfile}/app.asar" && builtins.hasContext browsec.profile;
    assert !(browsecUnit.unitConfig ? ConditionPathExists);
    assert browsecSecret.owner == "root" && browsecSecret.mode == "0400" && browsecSecret.restartUnits == ["browsec-headless.service"];
    assert browsec.auth.credentialsFile == browsecSecret.path && browsecSecret.path == "/run/secrets/browsec/credentials";
    assert browsecUnit.serviceConfig.LoadCredential == "browsec.json:${browsecSecret.path}";
    assert lib.hasInfix "--credentials-file %d/browsec.json --source-country ru --auto-login --auto-relogin" browsecUnit.serviceConfig.ExecStart;
    assert browsec.socks.address == "127.0.0.1" && !lib.elem browsec.socks.port taiLung.networking.firewall.allowedTCPPorts;
    assert taiLung.systemd.services.flaresolverr.environment.PROXY_URL == "socks5://127.0.0.1:${toString browsec.socks.port}";
    assert taiLung.systemd.services.jellyfin.environment.HTTPS_PROXY == taiLung.systemd.services.flaresolverr.environment.PROXY_URL;
    assert lib.elem "127.0.0.1" (lib.splitString "," taiLung.systemd.services.jellyfin.environment.NO_PROXY);
    assert lib.elem browsec.controlGroup taiLung.users.users.server.extraGroups && browsec.tun.controlGroup == null;
    assert guard.requiredBy == [] && guard.onFailure == [] && lib.elem "sysinit.target" guard.wantedBy;
    assert lib.all (name: !lib.elem "browsec-guard.service" taiLung.systemd.services.${name}.bindsTo) ["sshd" "qbittorrent" "jellyfin"];
    assert lib.all (name: let
      unit = taiLung.systemd.services.${name};
    in
      unit.serviceConfig.User
      == name
      && taiLung.users.users.${name}.uid == taiLung.sanctum.media.uids.${name}
      && lib.elem "browsec-guard.service" unit.bindsTo
      && lib.elem "${name}.service" guard.before)
    searchers;
    assert taiLung.sops.age.keyFile == "/home/server/.config/sops/age/keys.txt";
    assert lib.elem pkgs.ghostty.terminfo taiLung.environment.systemPackages;
    assert taiLung.users.users.server.linger && rexUnit.unitConfig.ConditionUser == "server";
    assert rexUnit.enable && lib.elem "default.target" rexUnit.wantedBy && !rexUnit.restartIfChanged;
    assert rexUnit.serviceConfig.ExecStart == "${rex}/bin/rex server run" && rexUnit.serviceConfig.Restart == "always";
    assert !(taiLung.systemd.services ? rex);
    assert !lib.elem deployPackage taiLung.environment.systemPackages;
    assert lib.elem deployPackage gru.environment.systemPackages;
    assert !taiLung.features.deploy-rs.server.passwordlessSudo;
    assert !hasPasswordlessSudo;
    assert self.deploy.nodes.tai-lung.hostname == "ssmirnovd.online";
      pkgs.runCommand "tai-lung-invariants" {
        systemPath = taiLung.system.build.toplevel;
        systemClosure = pkgs.closureInfo {rootPaths = [taiLung.system.build.toplevel];};
      } ''
        test "$systemPath/sw/bin/browsec" -ef "${browsec.package}/bin/browsec"
        test -e "$systemPath/etc/systemd/system/multi-user.target.wants/browsec-mode-split.service"
        test -e "$systemPath/etc/systemd/system/multi-user.target.wants/browsec-headless.service"
        grep -Fxq '${browsecProfile}' "$systemClosure/store-paths"
        grep -Fq '${browsec.profile}' "$systemPath/etc/systemd/system/browsec-headless.service"
        test ! -e "$systemPath/etc/systemd/system/xray.service"
        test ! -e "$systemPath/sw/bin/ghostty"
        test -e "$systemPath/sw/share/terminfo/x/xterm-ghostty"
        test "$systemPath/sw/bin/rex" -ef "${rex}/bin/rex"
        test -e "$systemPath/etc/systemd/user/default.target.wants/rex.service"
        touch "$out"
      '';
  in {
    checks =
      lib.mapAttrs' (name: module: {
        name = "nixos-module-${name}";
        value = evaluationCheck name module;
      })
      leaves
      // lib.mapAttrs' (name: module: {
        name = "nixos-aggregate-${name}";
        value = evaluationCheck "aggregate-${name}" module;
      })
      aggregates
      // lib.mapAttrs' (name: module: {
        name = "nixos-enabled-${name}";
        value = evaluationCheck "enabled-${name}" module;
      })
      enabledLeaves
      // lib.mapAttrs hostEvaluationCheck hostsForSystem
      // {nixos-inventory = inventory;}
      // lib.optionalAttrs (hostsForSystem ? gru) {gru-browsec = gruBrowsec;}
      // lib.optionalAttrs isTaiLungSystem {
        tai-lung-toplevel = taiLung.system.build.toplevel;
        tai-lung-invariants = taiLungInvariants;
        tai-lung-settings = import ./_tai-lung-settings.nix {inherit inputs self lib pkgs;};
      };
  };
}
