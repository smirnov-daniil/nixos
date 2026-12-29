{
  node,
  lib,
  deployment,
  extend,
  custom,
  reduced,
}: let
  inherit (lib) mkForce;
  cfg = node.config;
  other = {
    endpoint = "10.17.0.2";
    interface = "mesh-test";
    prefixes = ["10.17.0.0/16" "fd43:1::/48"];
  };
  lanNetworks = ["192.168.42.0/24"];
  rejects = value: !(builtins.tryEval (builtins.deepSeq value true)).success;
  connect = link: networks: policy:
    extend {
      services.tailscale.enable = mkForce false;
      access.deployFrom = lib.mkIf (policy != null) (mkForce policy);
      features.mesh = {inherit link;};
      features.deploy-rs.server = {
        lanNetworks = mkForce networks;
        authorizedKeys = mkForce custom.features.deploy-rs.server.authorizedKeys;
      };
      users.users.operator.openssh.authorizedKeys.keys = mkForce custom.users.users.operator.openssh.authorizedKeys.keys;
    };
  alternate = connect other lanNetworks null;
  replaced = extend {features.mesh.link = other;};
  restricted = connect other lanNetworks ["lan"];
  lanOnly = connect null lanNetworks null;
  closed = connect null [] null;
  withoutHomepage = extend {sanctum.homepage.enable = mkForce false;};
  settings = c: builtins.fromJSON (builtins.toJSON (import ../tools/_deploy-route.nix c));
  route = c: host: networks: webNetworks: let
    target = deployment c;
    port = c.sanctum.nginx.sshOverTls.sshPort;
    inherit (c.services.openssh) extraConfig settings;
    rule = user:
      lib.hasInfix ''
        Match User ${user}
          AllowUsers ${lib.concatMapStringsSep " " (prefix: "${user}@${prefix}") networks}
          AuthenticationMethods publickey
          AuthorizedKeysFile /etc/ssh/authorized_keys.d/%u
          DisableForwarding yes
      ''
      extraConfig;
    web = name: let
      service = c.sanctum.services.${name};
      vhost = c.services.nginx.virtualHosts.${service.domain};
      acl = lib.concatMapStrings (prefix: "allow ${prefix};\n") webNetworks + "deny all;";
    in
      service.allowedNetworks == webNetworks && lib.hasInfix acl vhost.extraConfig;
  in
    assert target.hostname == host && target.sshUser == "deploy" && !target.interactiveSudo;
    assert target.sshOpts
    == [
      "-p"
      (toString port)
      "-i"
      "~/.ssh/tai-lung-deploy"
      "-o"
      "IdentitiesOnly=yes"
      "-o"
      "StrictHostKeyChecking=yes"
      "-o"
      "ForwardAgent=no"
    ];
    assert rule "deploy" && rule "operator";
    assert lib.hasInfix "DisableForwarding yes\n  PermitTTY no\nMatch all" extraConfig;
    assert lib.all (user: !lib.hasInfix "${user}@100.64.0.0/10" extraConfig && !lib.hasInfix "${user}@fd7a:115c:a1e0::/48" extraConfig) ["deploy" "operator"];
    assert lib.all web ["ttyd" "homepage" "updaterr"];
    assert !c.services.tailscale.enable && !lib.elem "tailscale0" c.networking.firewall.trustedInterfaces;
    assert settings.DenyUsers == null || lib.all (name: !lib.elem name settings.DenyUsers) ["deploy" "operator"]; true;
  power = cfg.systemd.settings.Manager;
  sleep = cfg.systemd.sleep.settings.Sleep;
  login = cfg.services.logind.settings.Login;
  invalidFlags = flags: let
    bad = extend {services.tailscale = flags;};
  in
    lib.any (entry: !entry.assertion && lib.hasPrefix "Tai Lung requires OpenSSH" entry.message) bad.assertions;
in
  assert lib.all (names: rejects (connect other lanNetworks names).access.deployFrom) [[] ["lan" "lan"] ["mesh" "public"]];
  assert route alternate other.endpoint (lanNetworks ++ other.prefixes) (lanNetworks ++ other.prefixes);
  assert cfg.access.deployFrom == (import ../hosts/tai-lung).access.deployFrom;
  assert (settings cfg).auto == (!cfg.features.deploy-rs.server.enable || lib.elem "mesh" cfg.access.deployFrom);
  assert (settings cfg).mesh
  == (
    if cfg.features.mesh.link == null
    then null
    else {inherit (cfg.features.mesh.link) endpoint directIPv4Probe;}
  );
  assert (settings alternate).auto && !(settings restricted).auto && (settings restricted).lan;
  assert route restricted other.endpoint lanNetworks (lanNetworks ++ other.prefixes);
  assert alternate.features.mesh.link.directIPv4Probe == null;
  assert lib.hasInfix "Match User git\n  AllowUsers git@10.17.0.0/16 git@fd43:1::/48\n" alternate.services.openssh.extraConfig;
  assert alternate.services.openssh.settings.DenyUsers == null || !lib.elem "git" alternate.services.openssh.settings.DenyUsers;
  assert lib.elem "git" lanOnly.services.openssh.settings.DenyUsers;
  assert !lib.hasInfix "git@" lanOnly.services.openssh.extraConfig;
  assert lanOnly.sanctum.pecunia.api.tailnetPort == null && !(lanOnly.systemd.services ? pecunia-https);
  assert lanOnly.systemd.services.pecunia-api.serviceConfig.IPAddressAllow == "localhost";
  assert lib.all (c:
    !(c.systemd.services ? pecunia-https)
    && lib.any (entry: !entry.assertion && entry.message == "Pecunia requires a private HTTPS adapter for the requested port.") c.assertions)
  [alternate replaced];
  assert route lanOnly lanOnly.networking.hostName lanNetworks lanNetworks;
  assert lib.all (user: lib.elem user closed.services.openssh.settings.DenyUsers && !lib.hasInfix "Match User ${user}" closed.services.openssh.extraConfig) ["operator" "deploy"];
  assert !closed.features.deploy-rs.server.enable && !(closed.users.users ? deploy);
  assert !(lib.any (rule: lib.elem "deploy" rule.users) closed.security.sudo.extraRules);
  assert (deployment closed).interactiveSudo && (deployment closed).sshUser == closed.preferences.user.name;
  assert lib.all (
    name: let
      service = closed.sanctum.services.${name};
    in
      service.allowedNetworks
      == ["127.0.0.1/32" "::1/128"]
      && lib.hasInfix "allow 127.0.0.1/32;\nallow ::1/128;\ndeny all;" closed.services.nginx.virtualHosts.${service.domain}.extraConfig
      && lib.any (entry: !entry.assertion && entry.message == "Tai Lung private network policy mismatch for ${name}.") closed.assertions
  ) ["ttyd" "homepage" "updaterr"];
  assert invalidFlags {extraSetFlags = ["--ssh"];};
  assert invalidFlags {extraUpFlags = ["-ssh=true"];};
  assert cfg.boot.kernel.sysctl."kernel.panic" == 10 && power.RuntimeWatchdogSec == "30s" && power.RebootWatchdogSec == "5min";
  assert lib.all (key: sleep.${key} == "no") ["AllowSuspend" "AllowHibernation" "AllowHybridSleep" "AllowSuspendThenHibernate"];
  assert lib.all (key: login.${key} == "ignore") ["HandleLidSwitch" "HandleLidSwitchDocked" "HandleLidSwitchExternalPower" "HandlePowerKey" "HandleSuspendKey" "IdleAction"];
  assert !cfg.services.openvpn.servers.somevpn.autoStart;
  assert cfg.networking.interfaces.${cfg.server.lan}.useDHCP && cfg.sanctum.homepage.networkInterface == cfg.server.lan;
  assert custom.sanctum.tcpPorts.minecraft == [25575] && reduced.sanctum.tcpPorts.minecraft == [];
  assert cfg.services.minecraft-servers.servers.minecraft-server.package == node.pkgs.vanillaServers."vanilla-${cfg.server.minecraftVersion}";
  assert custom.services.glances.extraArgs == ["--webserver" "--bind" "127.0.0.1"];
  assert !withoutHomepage.services.glances.enable && !lib.elem "--bind" withoutHomepage.services.glances.extraArgs;
  assert !(withoutHomepage.systemd.services ? homepage-dashboard) && !lib.any (lib.hasPrefix "homepage/") (builtins.attrNames withoutHomepage.sops.secrets); true
