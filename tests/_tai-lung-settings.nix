{
  self,
  inputs,
  lib,
  pkgs,
}: let
  node = self.nixosConfigurations.tai-lung;
  deploy = self.deploy.nodes.tai-lung;
  deployment = config: let
    host = import ../hosts/tai-lung/default.nix {
      inherit inputs;
      self = self // {nixosConfigurations.tai-lung = node // {inherit config;};};
    };
  in
    host.flake.deploy.nodes.tai-lung;
  extend = module: (node.extendModules {modules = [module];}).config;
  inherit (lib) mkForce;
  reduced = extend {
    sanctum.media.enable = mkForce false;
    services.minecraft-servers.enable = mkForce false;
    services.tailscale.enable = mkForce false;
    services.openssh.ports = [2202];
    sanctum.nginx.sshOverTls.plainSsh = mkForce false;
  };
  custom = extend {
    preferences.user.name = mkForce "fixture";
    users.users.fixture.home = mkForce "/srv/operator";
    services.openssh.ports = [2222];
    services.minecraft-servers.servers.minecraft-server.serverProperties.server-port = 25575;
    services.tailscale.interfaceName = "tail-test";
    sanctum = {
      domain = mkForce "example.org";
      nginx.httpsPort = 9443;
      skinem.domain = "bill.example.org";
      media.yandexMusic.enable = mkForce false;
      media.trackfs.enable = mkForce false;
      navidrome.enable = mkForce false;
    };
    nixflix.radarr.config.hostConfig.port = 18787;
  };
  contract = cfg: let
    inherit (cfg) networking services sanctum;
    inherit (networking.firewall) allowedTCPPorts trustedInterfaces;
    enabled = name: cfg.systemd.services.${name}.enable or false;
    exists = name: sanctum.services.${name}.enable or false;
    inherit (cfg.preferences.user) name;
  in
    assert cfg.features.deploy-rs.server.user == name && cfg.features.rex-session.user == name && sanctum.terminalUser == name;
    assert cfg.sops.age.keyFile == "${cfg.users.users.${name}.home}/.config/sops/age/keys.txt";
    assert lib.elem services.tailscale.interfaceName trustedInterfaces == services.tailscale.enable;
    assert lib.all (port: lib.elem port allowedTCPPorts) services.openssh.ports;
    assert lib.all (service: exists service == sanctum.media.enable) ["jellyfin" "qbittorrent" "radarr" "updaterr"];
    assert lib.all (unit: enabled unit == sanctum.media.enable) ["jellyfin" "radarr" "flaresolverr" "browsec-guard" "updaterr" "jellystat"];
    assert lib.all enabled ["scrutiny" "uptime-kuma" "vaultwarden"];
    assert lib.all (unit: !(enabled unit)) ["tai-music-fetch" "tai-albums" "tai-soul" "trackfs" "navidrome"];
      builtins.seq cfg.system.build.toplevel.drvPath true;
in
  assert deploy.hostname == node.config.sanctum.domain && deploy.sshUser == node.config.features.deploy-rs.server.user;
  assert deploy.interactiveSudo;
  assert (deployment custom).hostname == "example.org" && (deployment custom).sshUser == "fixture";
  assert (deployment custom).sshOpts == ["-p" "9443"];
  assert (deployment reduced).sshOpts == ["-p" "2202"];
  assert contract custom && contract reduced;
  assert custom.sanctum.nginx.sshOverTls.sshPort == 2222;
  assert lib.all (port: lib.elem port custom.networking.firewall.allowedTCPPorts) [2222 25575 9443];
  assert lib.intersectLists [22 443 25565] custom.networking.firewall.allowedTCPPorts == [];
  assert !lib.elem "tailscale0" custom.networking.firewall.trustedInterfaces;
  assert !lib.elem 25565 reduced.networking.firewall.allowedTCPPorts;
  assert custom.systemd.services.updaterr.environment.RADARR_URL == "http://127.0.0.1:18787";
  assert custom.sanctum.services.radarr.url == "https://radarr.example.org:9443";
  assert custom.sanctum.services.skinem.url == "https://bill.example.org:9443";
  assert custom.sanctum.skinem.environment.TELEGRAM_LOGIN_REDIRECT_URI == "https://bill.example.org:9443/";
  assert !custom.sanctum.feishin.enable && !reduced.sanctum.feishin.enable;
  assert reduced.sanctum.media.requiredPaths == [];
  assert reduced.systemd.services.tai-media-keys.unitConfig.ConditionPathExists == [];
  assert !(reduced.sops.secrets ? "browsec/credentials");
    pkgs.runCommand "tai-lung-settings" {} "touch $out"
