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
    browsecProfile = inputs.browsec-headless.packages.${system}.desktop-profile;
    check = let
      client = gru.services.browsec-headless;
      user = gru.preferences.user.name;
      secret = gru.sops.secrets."browsec/credentials";
      units = gru.systemd.services;
      daemon = units.browsec-headless.serviceConfig;
      policy = units.browsec-policy.serviceConfig;
      ports = [client.socks.port 14081 14082];
    in
      assert gru.sops.age.keyFile == "${gru.users.users.${user}.home}/.config/sops/age/keys.txt";
      assert client.enable && client.desktop.enable && client.desktop.user == user;
      assert client.profile == "${browsecProfile}/app.asar";
      assert client.controlGroup == "browsec-desktop" && lib.elem client.controlGroup gru.users.users.${user}.extraGroups;
      assert client.auth.autoLogin && client.auth.autoRelogin;
      assert secret.owner == "root" && secret.mode == "0400" && secret.restartUnits == ["browsec-headless.service"];
      assert client.auth.credentialsFile == secret.path && daemon.LoadCredential == "browsec.json:${secret.path}";
      assert daemon.User == "browsec-headless" && lib.hasInfix "--desktop-user ${user}" daemon.ExecStart;
      assert policy.User == user && policy.CapabilityBoundingSet == "" && policy.ProtectHome == "tmpfs";
      assert units.browsec-dns.serviceConfig.CapabilityBoundingSet == "";
      assert units.browsec-desktop-guard.serviceConfig.CapabilityBoundingSet == ["CAP_NET_ADMIN"];
      assert client.socks.address == "127.0.0.1" && lib.intersectLists ports (gru.networking.firewall.allowedTCPPorts ++ gru.networking.firewall.allowedUDPPorts) == [];
      assert lib.elem gru.features.deploy-rs.initiator.package gru.environment.systemPackages;
      assert gru.services.tailscale.enable && gru.features.deploy-rs.initiator.enable && gru.networking.networkmanager.enable;
      assert !(units ? browsec-tun) && !(gru.security.wrappers ? browsec-browbox);
      assert lib.elem client.package gru.environment.systemPackages && !lib.elem self.packages.${system}.browsec gru.environment.systemPackages;
        pkgs.runCommand "gru-browsec" {} ''
          test -x ${lib.getExe client.package}
          test -s ${client.profile}
          test -f ${gru.environment.etc."browsec-desktop.json".source}
          touch "$out"
        '';
  in {
    checks = lib.optionalAttrs (node.pkgs.stdenv.hostPlatform.system == system && gru.services.browsec-headless.enable) {gru-browsec = check;};
  };
}
