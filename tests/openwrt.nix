{
  self,
  lib,
  ...
}: {
  perSystem = {pkgs, ...}: let
    inherit (self.openwrtConfigurations) slade;
    data = import ../hosts/slade;
    lan = {
      hostname = "slade";
      subnet = 41;
      dhcpStart = 6;
      dhcpLimit = 249;
      leaseHours = 12;
      spare = 5;
      hosts = {
        tai-lung = {
          address = 2;
          mac = "02:00:00:00:00:02";
        };
        gru = {
          address = 3;
          mac = "02:00:00:00:00:03";
        };
      };
    };
    fixture = {
      networking.lan = lib.mkOverride 60 lan;
      firmware.configHash = data.firmware.configHash;
      features = {
        inherit (data.features) wifi ssh;
        dns.domain = "lan";
        sanctum = {
          host = "tai-lung";
          dns = true;
        };
      };
    };
    binding = nixosConfigurations: import ../hosts/slade/configuration.nix {inherit nixosConfigurations;};
    configuration = hosts: declaration: {
      imports = [(binding hosts)];
      config = declaration;
    };
    evaluateWith = configuration: changes:
      import ../openwrt {
        inherit lib;
        modules = [self.openwrtModules.slade-hardware configuration changes];
      };
    evaluate = evaluateWith self.openwrtModules.slade-configuration;
    isolated = configuration (throw "Disabled DNS evaluated the server");
    withoutDNS = evaluateWith (isolated (fixture
      // {
        features = removeAttrs fixture.features ["sanctum"];
      })) {};
    dnsFixture = nginx: let
      service = name: {
        enable = true;
        domain = "${name}.example.org";
        allowedNetworks = [];
      };
      hosts.tai-lung.config = {
        services.nginx.virtualHosts = lib.genAttrs ["public.example.org" "private.example.org" "disabled.example.org"] (_: {});
        sanctum = {
          inherit nginx;
          domain = "example.org";
          services = {
            public = service "public";
            private = service "private" // {allowedNetworks = ["192.0.2.0/24" (mkPlan lan).cidr];};
            disabled = service "disabled" // {enable = false;};
            missing = service "missing";
          };
        };
      };
    in
      evaluateWith (configuration hosts fixture);
    dnsRecords = nginx: (dnsFixture nginx {}).config.features.dns.overrides;
    nginx = {
      enable = true;
      httpPort = 8080;
      httpsPort = 9443;
      sshOverTls = {
        enable = true;
        domain = "ssh.example.org";
      };
    };
    records = {
      "example.org" = "tai-lung";
      "public.example.org" = "tai-lung";
      "private.example.org" = "tai-lung";
    };
    invalid = [
      {
        features.sanctum = {
          dns = lib.mkForce true;
          host = lib.mkForce null;
        };
      }
      {
        features.sanctum = {
          forwardWeb = lib.mkForce true;
          host = lib.mkForce "unknown";
        };
      }
      {networking.lan = lib.mkForce ((mkPlan lan) // {gateway = "192.168.42.1";});}
      {features.dns.overrides."example.org" = "unknown";}
      {features.dns.overrides."bad'.example.org" = "gru";}
      {features.dns.overrides."*.example.org" = "gru";}
      {features.dns.overrides."slade.lan" = "gru";}
      {hardware.device = lib.mkForce "other";}
      {features.wifi.channel5g = lib.mkForce 6;}
      {features.wifi.ssid = lib.mkForce "invalid'";}
      {features.firewall.forwards.unknown.tcp = [10000];}
      {
        features.firewall.forwards = {
          gru.tcp = [10000];
          tai-lung.tcp = [10000];
        };
      }
      {features.firewall.forwards.gru.tcp = [65536];}
      {firmware.packages = lib.mkForce ["dropbear"];}
    ];
    mkPlan = import ../lib/lan-plan.nix {inherit lib;};
    rendersLan = router:
      lib.hasInfix "option ipaddr '${router.plan.gateway}'" router.profile.network
      && lib.hasInfix "option start '${toString router.plan.dhcpStart}'" router.profile.dhcp
      && lib.hasInfix "option limit '${toString router.plan.dhcpLimit}'" router.profile.dhcp
      && lib.all (host: lib.hasInfix "option mac '${host.mac}'\n  option ip '${host.ip}'" router.profile.dhcp) (lib.attrValues router.plan.hosts);
    alternate = dnsFixture nginx {
      features.sanctum.forwardWeb = true;
      networking.lan = lib.mkForce (mkPlan (lan
        // {
          subnet = 42;
          dhcpStart = 20;
          dhcpLimit = 100;
        }));
      features.dns.overrides."work.example.org" = "gru";
    };
    forward = server:
      dnsFixture server {
        features.sanctum = {
          dns = lib.mkForce false;
          forwardWeb = true;
        };
      };
    changed = dnsFixture nginx {
      features.sanctum.forwardWeb = true;
      features.wifi.ssid = lib.mkForce "fixture";
      features.firewall.forwards.gru.tcp = [10000];
      features.dhcp.leaseHours = lib.mkForce 8;
      features.dns.overrides."extra.example.org" = "gru";
      features.dns.domain = lib.mkForce "house";
      firmware.packages = ["kmod-wireguard"];
    };
  in {
    checks.openwrt-slade = assert lib.all (changes: !(builtins.tryEval (dnsFixture nginx changes)).success) invalid;
    assert !(self.nixosConfigurations ? slade);
    assert slade.plan.hostname == "slade";
    assert (evaluate {networking.lan = lib.mkForce (import ../profiles/home-lan.nix);}).plan == slade.plan;
    assert withoutDNS.config.features.dns.overrides == {};
    assert (dnsFixture nginx {}).config.features.firewall.forwards == {};
    assert dnsRecords (nginx // {enable = false;}) == {};
    assert dnsRecords (nginx // {sshOverTls.enable = false;}) == records;
    assert dnsRecords nginx == records // {"ssh.example.org" = "tai-lung";};
    assert (evaluateWith (isolated fixture) {features.sanctum.dns = lib.mkForce false;}).config.features.dns.overrides == {};
    assert (forward nginx).config.features.dns.overrides == {};
    assert (forward nginx).config.features.firewall.forwards.tai-lung.tcp == [8080 9443];
    assert !(builtins.tryEval (forward (nginx // {enable = false;}))).success;
    assert lib.hasInfix "option name 'extra.example.org'\n  option ip '${changed.plan.hosts.gru.ip}'" changed.profile.dhcp;
    assert let
      cfg = data.features.sanctum or {};
      server = self.nixosConfigurations.${cfg.host}.config.sanctum;
    in
      (!(cfg.dns or false) || !server.nginx.enable || slade.config.features.dns.overrides.${server.domain} == cfg.host)
      && (!(cfg.forwardWeb or false) || lib.all (port: lib.elem port slade.config.features.firewall.forwards.${cfg.host}.tcp) [server.nginx.httpPort server.nginx.httpsPort]);
    assert changed.config.firmware.extraPackages == ["kmod-wireguard"];
    assert lib.hasInfix "option ssid 'fixture'" changed.profile.wireless;
    assert lib.hasInfix "option domain 'house'" changed.profile.dhcp;
    assert lib.hasInfix "option leasetime '8h'" changed.profile.dhcp;
    assert lib.hasInfix "option dest_ip '${changed.plan.hosts.gru.ip}'" changed.profile.firewall;
    assert lib.hasInfix "option dest_port '10000'" changed.profile.firewall;
    assert changed.profile.network == withoutDNS.profile.network;
    assert alternate.plan.cidr == "192.168.42.0/24";
    assert !(alternate.config.features.dns.overrides ? "private.example.org");
    assert lib.hasInfix "option name 'public.example.org'\n  option ip '${alternate.plan.hosts.tai-lung.ip}'" alternate.profile.dhcp;
    assert alternate.plan.gateway == "192.168.42.1";
    assert alternate.plan.spare == "192.168.42.5";
    assert alternate.plan.hosts.gru.ip == "192.168.42.3";
    assert alternate.plan.hosts.tai-lung.ip == "192.168.42.2";
    assert lib.all rendersLan [slade changed alternate];
    assert lib.hasInfix "option name 'work.example.org'\n  option ip '${alternate.plan.hosts.gru.ip}'" alternate.profile.dhcp;
    assert lib.hasInfix "option dest_ip '${alternate.plan.hosts.tai-lung.ip}'" alternate.profile.firewall;
      pkgs.runCommand "openwrt-slade-check" {} ''
        test -f ${self.packages.${pkgs.stdenv.hostPlatform.system}.rd05-slade}/etc/config/firewall
        touch "$out"
      '';
  };
}
