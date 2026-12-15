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
        self.nixosModules.sanctum-sonarr
        self.nixosModules.sanctum-radarr
        self.nixosModules.sanctum-croc
        {
          boot.isContainer = true;
          system.stateVersion = "25.11";
          users.users.operator.isNormalUser = true;
          services.openssh.enable = true;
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
            sonarr.enable = true;
            croc.enable = true;
            services.ttyd.allowedNetworks = ["100.64.0.0/10" "192.0.2.0/24"];
          };
        }
      ];
    };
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
    assert builtins.all (item: item.assertion) config.assertions;
    assert config.sanctum.reservedDomains == ["example.org" "remote.example.org"];
    assert ttyd.enable && ttyd.writeable && ttyd.checkOrigin;
    assert ttyd.interface == "127.0.0.1" && !(builtins.elem ttyd.port allowedTCPPorts);
    assert config.systemd.services.ttyd.serviceConfig.User == "operator";
    assert ttyd.username == "operator" && ttyd.passwordFile == config.sops.secrets.ttyd.path;
    assert config.systemd.services.ttyd.serviceConfig.LoadCredential == "TTYD_PASSWORD_FILE:${ttyd.passwordFile}";
    assert cockpit.enable && !cockpit.openFirewall && !(builtins.elem cockpit.port allowedTCPPorts);
    assert config.security.pam.services.cockpit.startSession && !web.LoginTo;
    assert builtins.elem "https://cockpit.example.org" cockpit.allowed-origins;
    assert builtins.elem (lib.last config.systemd.sockets.cockpit.listenStreams) [(toString cockpit.port) "127.0.0.1:${toString cockpit.port}"];
    assert web.ProtocolHeader == "X-Forwarded-Proto" && web.ForwardedForHeader == "X-Forwarded-For";
    assert builtins.all (host: host.forceSSL && host.enableACME && host.locations."/".proxyWebsockets) [terminal console];
    assert terminal.locations."/".proxyPass == "http://127.0.0.1:${toString ttyd.port}";
    assert console.locations."/".proxyPass == "http://127.0.0.1:${toString cockpit.port}";
    assert terminal.extraConfig == "allow 100.64.0.0/10;\nallow 192.0.2.0/24;\ndeny all;\n";
    assert console.extraConfig == "";
    assert admin.Terminal.href == "https://terminal.example.org";
    assert admin.Cockpit.href == "https://cockpit.example.org";
    assert !config.services.radarr.enable && !(config.sanctum.services ? radarr);
    assert config.services.croc.enable && !(config.sanctum.services ? croc);
    assert config.services.sonarr.enable && !config.services.sonarr.openFirewall;
    assert virtualHosts."sonarr.example.org".locations."/".proxyPass == "http://127.0.0.1:8989";
    assert media.sonarr.href == "https://sonarr.example.org";
    assert media.sonarr.siteMonitor == media.sonarr.href;
    assert media.sonarr.icon == "sonarr.svg" && !(media.sonarr ? widget); true;
  in {
    checks.sanctum-invariants = assert invariants; pkgs.runCommand "sanctum-invariants" {} "touch $out";
  };
}
