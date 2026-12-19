{
  inputs,
  self,
  ...
}: {
  perSystem = {
    pkgs,
    system,
    ...
  }: let
    lib = inputs.nixpkgs.lib;
    fixture = lib.nixosSystem {
      inherit system;
      modules = [
        self.nixosModules.sanctum-nginx
        self.nixosModules.sanctum-ttyd
        self.nixosModules.sanctum-cockpit
        self.nixosModules.sanctum-homepage
        self.nixosModules.sanctum-media
        self.nixosModules.sanctum-navidrome
        self.nixosModules.sanctum-feishin
        self.nixosModules.sanctum-vaultwarden
        self.nixosModules.sanctum-microbin
        self.nixosModules.sanctum-croc
        {
          boot.isContainer = true;
          system.stateVersion = "25.11";
          users.users.operator.isNormalUser = true;
          services.openssh.enable = true;
          services.navidrome.settings = {
            Port = 14533;
            DataFolder = "/var/lib/test-music";
          };
          sops.defaultSopsFile = ../hosts/tai-lung/secrets/secrets.yaml;
          sops.age.keyFile = "/tmp/test-age-key";
          sanctum = {
            domain = "example.org";
            terminalUser = "operator";
            nginx.enable = true;
            nginx.sshOverTls.enable = true;
            ttyd.enable = true;
            cockpit.enable = true;
            homepage.enable = true;
            navidrome.enable = true;
            feishin.enable = true;
            services.navidrome.domain = "listen.example.org";
            services.navidrome.allowedNetworks = [];
            services.feishin.port = 14534;
            croc.enable = true;
            services.ttyd.allowedNetworks = ["100.64.0.0/10" "192.0.2.0/24"];
          };
        }
      ];
    };
    variant = module: (fixture.extendModules {modules = [module];}).config;
    alternate = multiplex:
      variant {
        services.openssh.ports = [2222];
        sanctum = {
          nginx = {
            httpPort = 8088;
            httpsPort = 9443;
            sshOverTls.enable = lib.mkForce multiplex;
          };
          vaultwarden.enable = true;
          microbin.enable = true;
          microbin.maxUploadMiB = 32;
          homepage.title = "Fixture";
          homepage.networkInterface = "eth42";
          services.microbin.domain = "paste.example.org";
        };
      };
    direct = alternate false;
    shared = alternate true;
    nginxConfig = host: host.environment.etc."nginx/nginx.conf".source;
    noMusic = variant {sanctum.navidrome.enable = lib.mkForce false;};
    noProxy = variant {sanctum.services.navidrome.reverseProxy = false;};
    aliases = variant {
      sanctum = {
        ttyd.domain = "shell.example.org";
        services.homepage.port = 17681;
        services.cockpit.domain = "admin.example.org";
        cockpit.port = 19090;
        cockpit.allowedNetworks = ["192.0.2.0/24"];
        feishin.port = lib.mkForce 14535;
      };
    };
    wrongSsh = variant {
      services.openssh.listenAddresses = [
        {
          addr = "192.0.2.1";
          port = 2022;
        }
      ];
    };
    valid = host: lib.all (item: item.assertion) host.assertions;
    checkAlternate = host: let
      inherit (host.services) nginx;
      terminalHost = nginx.virtualHosts."terminal.example.org";
      redirect = nginx.virtualHosts."http://terminal.example.org";
      links = lib.mergeAttrsList (lib.concatMap (group: group.Admin or []) host.services.homepage-dashboard.services);
    in
      assert valid host;
      assert lib.all (port: lib.elem port host.networking.firewall.allowedTCPPorts) [8088 9443];
      assert lib.intersectLists [80 443] host.networking.firewall.allowedTCPPorts == [];
      assert nginx.defaultHTTPListenPort == 8088 && nginx.defaultSSLListenPort == 9443;
      assert terminalHost.onlySSL && terminalHost.useACMEHost == redirect.serverName && redirect.enableACME;
      assert redirect.locations."/".return == "301 https://terminal.example.org:9443$request_uri";
      assert lib.hasInfix "proxy_set_header Host terminal.example.org:9443;" terminalHost.locations."/".extraConfig;
      assert host.services.feishin.settings.SERVER_URL == "https://listen.example.org:9443";
      assert host.services.vaultwarden.config.DOMAIN == "https://vault.example.org:9443";
      assert host.services.microbin.settings.MICROBIN_PUBLIC_PATH == "https://paste.example.org:9443/";
      assert host.services.microbin.settings.MICROBIN_MAX_FILE_SIZE_UNENCRYPTED_MB == 32;
      assert lib.all (name: let
        secret = host.sops.secrets.${name};
      in
        secret.restartUnits
        == ["${name}.service"]
        && lib.elem secret.path host.systemd.services.${name}.serviceConfig.EnvironmentFile) ["microbin" "vaultwarden"];
      assert lib.hasInfix "client_max_body_size 33m;" nginx.virtualHosts."paste.example.org".locations."/".extraConfig;
      assert host.services.homepage-dashboard.settings.title == "Fixture";
      assert (lib.mergeAttrsList (lib.concatMap (group: group.Glances or []) host.services.homepage-dashboard.services)).Network.widget.metric == "network:eth42";
      assert host.services.homepage-dashboard.allowedHosts == "home.example.org:9443";
      assert lib.elem "https://cockpit.example.org:9443" host.services.cockpit.allowed-origins;
      assert links.Terminal.href == "https://terminal.example.org:9443";
      assert links.Terminal.siteMonitor == links.Terminal.href; true;
    standalone =
      (lib.nixosSystem {
        inherit system;
        modules = [
          self.nixosModules.sanctum-navidrome
          {
            system.stateVersion = "25.11";
            sanctum.navidrome.enable = true;
            services.nginx.enable = true;
          }
        ];
      }).config;
    inherit (fixture) config;
    inherit (config.services) cockpit ttyd;
    inherit (config.services.nginx) virtualHosts;
    inherit (config.networking.firewall) allowedTCPPorts;
    terminal = virtualHosts."terminal.example.org";
    console = virtualHosts."cockpit.example.org";
    web = cockpit.settings.WebService;
    dashboard = category: lib.mergeAttrsList (lib.concatMap (group: group.${category} or []) config.services.homepage-dashboard.services);
    admin = dashboard "Admin";
    media = dashboard "Media";
    invariants = assert import ./_sanctum-registry.nix lib;
    assert valid config && checkAlternate direct && checkAlternate shared;
    assert valid aliases;
    assert aliases.sanctum.homepage.port == aliases.services.homepage-dashboard.listenPort && aliases.sanctum.homepage.port == 17681;
    assert aliases.services.nginx.virtualHosts."shell.example.org".locations."/".proxyPass == "http://unix:${aliases.services.ttyd.socket}:";
    assert aliases.sanctum.cockpit.domain == "admin.example.org";
    assert aliases.sanctum.services.cockpit.allowedNetworks == ["192.0.2.0/24"];
    assert lib.elem "https://admin.example.org" aliases.services.cockpit.allowed-origins;
    assert !lib.elem "https://cockpit.example.org" aliases.services.cockpit.allowed-origins;
    assert aliases.services.nginx.virtualHosts."admin.example.org".locations."/".proxyPass == "http://127.0.0.1:19090";
    assert (lib.head aliases.services.nginx.virtualHosts."feishin.localhost".listen).port == 14535;
    assert !valid wrongSsh;
    assert !valid (variant {sanctum.homepage.port = 14534;});
    assert !valid (variant {sanctum.services.ttyd.port = 17681;});
    assert !valid (variant {sanctum.nginx.sshOverTls.internalPorts.https = 14534;});
    assert !valid (variant {sanctum.nginx.httpPort = 443;});
    assert !valid (variant {sanctum.croc.port = 14533;});
    assert !valid (variant {sanctum.nginx.sshOverTls.sshPort = 2222;});
    assert !(noMusic.services.feishin.settings ? SERVER_URL);
    assert !(noProxy.services.feishin.settings ? SERVER_URL);
    assert !(noProxy.services.nginx.virtualHosts ? "listen.example.org");
    assert !(noProxy.systemd.services ? navidrome-public);
    assert !valid (variant {
      sanctum.services.navidrome.reverseProxy = false;
      sanctum.homepage.port = 14533;
    });
    assert shared.sanctum.nginx.sshOverTls.sshPort == 2222;
    assert lib.hasInfix "proxy_pass 127.0.0.1:2222;" shared.services.nginx.streamConfig;
    assert lib.hasInfix "listen 0.0.0.0:9443;" shared.services.nginx.streamConfig;
    assert direct.services.nginx.streamConfig == "";
    assert lib.sort builtins.lessThan config.sanctum.reservedDomains == ["example.org" "feishin.localhost" "remote.example.org"];
    assert config.services.homepage-dashboard.settings.title == config.sanctum.homepage.title;
    assert !(dashboard "Glances" ? Network);
    assert !valid (variant {sanctum.services.feishin.domain = "feishin.localhost";});
    assert ttyd.enable && ttyd.writeable && ttyd.checkOrigin;
    assert ttyd.interface == null && ttyd.socket == "/run/ttyd/terminal.sock" && !(builtins.elem ttyd.port allowedTCPPorts);
    assert config.systemd.services.ttyd.serviceConfig.User == "operator";
    assert config.sanctum.ttyd.username == "operator" && ttyd.username == null && ttyd.passwordFile == null;
    assert !lib.hasInfix "--credential" config.systemd.services.ttyd.script;
    assert config.systemd.services.ttyd-auth.serviceConfig.LoadCredential == "password:${config.sops.secrets.ttyd.path}";
    assert config.sops.secrets.ttyd.restartUnits == ["ttyd-auth.service"];
    assert cockpit.enable && !cockpit.openFirewall && !(builtins.elem cockpit.port allowedTCPPorts);
    assert config.security.pam.services.cockpit.startSession && !web.LoginTo;
    assert builtins.elem "https://cockpit.example.org" cockpit.allowed-origins;
    assert builtins.elem (lib.last config.systemd.sockets.cockpit.listenStreams) [(toString cockpit.port) "127.0.0.1:${toString cockpit.port}"];
    assert web.ProtocolHeader == "X-Forwarded-Proto" && web.ForwardedForHeader == "X-Forwarded-For";
    assert builtins.all (host: host.forceSSL && host.enableACME && host.locations."/".proxyWebsockets) [terminal console];
    assert terminal.locations."/".proxyPass == "http://unix:${ttyd.socket}:";
    assert terminal.locations."/".basicAuthFile == "/run/ttyd-auth/htpasswd";
    assert lib.hasInfix ''proxy_set_header Authorization "";'' terminal.locations."/".extraConfig;
    assert console.locations."/".proxyPass == "http://127.0.0.1:${toString cockpit.port}";
    assert virtualHosts."listen.example.org".locations."/".proxyPass == "http://127.0.0.1:14533";
    assert virtualHosts."music.example.org".locations."/".proxyPass == "http://127.0.0.1:14534";
    assert config.services.feishin.settings.SERVER_URL == "https://listen.example.org";
    assert (lib.head virtualHosts."feishin.localhost".listen).port == 14534;
    assert !lib.elem "trackfs.service" config.systemd.services.navidrome.requires;
    assert !(standalone.services.nginx.virtualHosts ? "navidrome.localhost");
    assert !(standalone.systemd.services ? navidrome-public);
    assert !(standalone.systemd.services.navidrome.environment ? ND_MUSICFOLDER);
    assert terminal.extraConfig == "allow 100.64.0.0/10;\nallow 192.0.2.0/24;\ndeny all;\n";
    assert console.extraConfig == "allow 127.0.0.1/32;\nallow ::1/128;\ndeny all;\n";
    assert virtualHosts."listen.example.org".extraConfig == "";
    assert admin.Terminal.href == "https://terminal.example.org";
    assert admin.Cockpit.href == "https://cockpit.example.org";
    assert !config.services.radarr.enable && !(config.sanctum.services ? radarr);
    assert config.services.croc.enable && !(config.sanctum.services ? croc);
    assert !config.services.sonarr.enable && !(config.sanctum.services ? sonarr);
    assert !(virtualHosts ? "sonarr.example.org") && media == {}; true;
  in {
    checks.navidrome-public = assert lib.hasInfix "sleep 10" config.systemd.services.navidrome-public.script;
      pkgs.runCommand "navidrome-public" {nativeBuildInputs = [pkgs.sqlite];} ''
        export RUNTIME_DIRECTORY="$PWD"
        sqlite3 navidrome.db 'CREATE TABLE user (is_admin INTEGER)'
        step=0
        advance_account_fixture() {
          case "$step" in
            0) test ! -f ready && sqlite3 navidrome.db 'INSERT INTO user VALUES (1)' || exit 1 ;;
            1) test -f ready && sqlite3 navidrome.db 'DELETE FROM user' || exit 1 ;;
            2) test ! -f ready && sqlite3 navidrome.db 'INSERT INTO user VALUES (1)' || exit 1 ;;
            3) test -f ready && mv navidrome.db saved.db || exit 1 ;;
            4) test ! -f ready && touch "$out" && exit 0 || exit 1 ;;
            *) exit 1 ;;
          esac
          step=$((step+1))
        }
        ${lib.replaceStrings ["/var/lib/test-music/navidrome.db" "sleep 10"] ["navidrome.db" "advance_account_fixture"] config.systemd.services.navidrome-public.script}
      '';
    checks.sanctum-invariants = assert invariants;
      pkgs.runCommand "sanctum-invariants" {
        inherit (pkgs) ripgrep;
        direct = nginxConfig direct;
        shared = nginxConfig shared;
      } ''
        for conf in "$direct" "$shared"; do
          "$ripgrep/bin/rg" -qF 'listen 0.0.0.0:8088' "$conf"
          "$ripgrep/bin/rg" -qF 'return 301 https://terminal.example.org:9443$request_uri;' "$conf"
        done
        "$ripgrep/bin/rg" -qF 'listen 0.0.0.0:9443 ssl' "$direct"
        "$ripgrep/bin/rg" -qF 'listen 127.0.0.1:8443 ssl' "$shared"
        touch "$out"
      '';
  };
}
