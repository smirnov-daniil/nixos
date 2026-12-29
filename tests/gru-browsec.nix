{
  inputs,
  self,
  ...
}: {
  perSystem = {
    lib,
    pkgs,
    system,
    ...
  }: let
    node = self.nixosConfigurations.gru;
    gru = node.config;
    data = import ../hosts/gru;
    meshEnabled = data.services.tailscale.enable or false;
    browsecProfile = inputs.browsec-headless.packages.${system}.desktop-profile;
    alternate = {
      environment.systemPackages = [pkgs.hello];
      systemd.services.test-routing = {
        wantedBy = ["multi-user.target"];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = lib.getExe pkgs.hello;
        };
      };
    };
    binding = secret: import ../hosts/gru/_bypass.nix {inherit self inputs secret;};
    unused = throw "An inactive bypass must not inspect Browsec credentials";
    fixture = modules:
      (inputs.nixpkgs.lib.nixosSystem {
        inherit system;
        modules =
          modules
          ++ [
            {
              boot.isContainer = true;
              system.stateVersion = "25.11";
            }
          ];
      }).config;
    disabled = {services.browsec-headless.desktop.enable = lib.mkForce false;};
    off = (node.extendModules {modules = [disabled];}).config;
    other = (node.extendModules {modules = [disabled alternate];}).config;
    unbound = fixture [(binding unused)];
    alice = fixture [
      (binding "test-routing")
      {
        services.browsec-headless = {
          desktop.enable = true;
          auth.sourceCountry = "de";
        };
        features.user-account.name = "alice";
        users.users.alice.isNormalUser = true;
      }
    ];
    noBrowsec = cfg:
      lib.all (attrs: !lib.any (lib.hasPrefix "browsec") (builtins.attrNames attrs)) [
        cfg.systemd.services
        cfg.systemd.timers
        cfg.systemd.user.services
        cfg.environment.etc
        cfg.users.users
        cfg.users.groups
        cfg.security.wrappers
        (cfg.sops.secrets or {})
      ]
      && !lib.elem alice.services.browsec-headless.package cfg.environment.systemPackages
      && !lib.elem self.packages.${system}.browsec cfg.environment.systemPackages;
    checkDesktop = cfg: secretName: country: let
      client = cfg.services.browsec-headless;
      user = cfg.features.user-account.name;
      secret = cfg.sops.secrets.${secretName};
      units = cfg.systemd.services;
      daemon = units.browsec-headless.serviceConfig;
      policy = units.browsec-policy.serviceConfig;
      ports = [client.socks.port 14081 14082];
    in
      assert client.auth.sourceCountry == country;
      assert client.enable && client.desktop.enable && client.desktop.user == user;
      assert client.profile == "${browsecProfile}/app.asar";
      assert client.controlGroup == "browsec-desktop" && lib.elem client.controlGroup cfg.users.users.${user}.extraGroups;
      assert client.auth.autoLogin && client.auth.autoRelogin;
      assert secret.owner == "root" && secret.mode == "0400" && secret.restartUnits == ["browsec-headless.service"];
      assert client.auth.credentialsFile == secret.path && daemon.LoadCredential == "browsec.json:${secret.path}";
      assert daemon.User == "browsec-headless" && lib.hasInfix "--desktop-user ${user}" daemon.ExecStart;
      assert policy.User == user && policy.CapabilityBoundingSet == "" && policy.ProtectHome == "tmpfs";
      assert units.browsec-dns.serviceConfig.CapabilityBoundingSet == "";
      assert units.browsec-desktop-guard.serviceConfig.CapabilityBoundingSet == ["CAP_NET_ADMIN"];
      assert client.socks.address == "127.0.0.1" && lib.intersectLists ports (cfg.networking.firewall.allowedTCPPorts ++ cfg.networking.firewall.allowedUDPPorts) == [];
      assert !(units ? browsec-tun) && !(cfg.security.wrappers ? browsec-browbox);
      assert lib.elem client.package cfg.environment.systemPackages && !lib.elem self.packages.${system}.browsec cfg.environment.systemPackages; true;
    checkSelection = cfg:
      if cfg.services.browsec-headless.desktop.enable or false
      then checkDesktop cfg "browsec/credentials" data.services.browsec-headless.auth.sourceCountry
      else noBrowsec cfg;
    check = let
      user = gru.features.user-account.name;
      target =
        if gru.services.browsec-headless.desktop.enable or false
        then gru
        else alice;
      client = target.services.browsec-headless;
    in
      assert lib.all noBrowsec [off unbound other];
      assert (gru.services.browsec-headless.desktop.enable or false) == (data.services.browsec-headless.desktop.enable or false);
      assert lib.all checkSelection [gru off];
      assert lib.elem pkgs.hello other.environment.systemPackages && other.systemd.services.test-routing.serviceConfig.ExecStart == lib.getExe pkgs.hello;
      assert !(off.systemd.services ? test-routing);
      assert !(off.services.browsec-headless.enable or false) && (off.services.browsec-headless.auth.credentialsFile or null) == null;
      assert !lib.elem "browsec-desktop" off.users.users.${user}.extraGroups;
      assert off.services.tailscale.enable == meshEnabled;
      assert (off.networking.networkmanager.ensureProfiles.profiles ? wg0) == ((data.features.wireguard.interfaces or {}) ? wg0);
      assert off.desktop.panel.provider.package == gru.desktop.panel.provider.package;
      assert lib.all (cfg: builtins.isString cfg.system.build.toplevel.drvPath) [off other];
      assert checkDesktop alice "test-routing" "de";
      assert alice.services.browsec-headless.desktop.user == "alice";
      assert gru.sops.age.keyFile == "${gru.users.users.${user}.home}/.config/sops/age/keys.txt";
      assert gru.services.tailscale.enable == meshEnabled && gru.networking.networkmanager.enable;
        pkgs.runCommand "gru-browsec" {} ''
          test -x ${lib.getExe client.package}
          test -s ${client.profile}
          test -f ${target.environment.etc."browsec-desktop.json".source}
          touch "$out"
        '';
  in {
    checks = lib.optionalAttrs (node.pkgs.stdenv.hostPlatform.system == system) {gru-browsec = check;};
  };
}
