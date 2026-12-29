{
  self,
  lib,
  ...
}: {
  perSystem = {pkgs, ...}: let
    inherit (self.openwrtConfigurations) slade;
    data = import ../hosts/slade;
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
    withoutDNS = evaluateWith (isolated (data
      // {
        features = removeAttrs data.features ["sanctum-dns"];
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
            private = service "private" // {allowedNetworks = ["192.0.2.0/24" slade.plan.cidr];};
            disabled = service "disabled" // {enable = false;};
            missing = service "missing";
          };
        };
      };
    in
      evaluateWith (configuration hosts data);
    dnsRecords = nginx: (dnsFixture nginx {}).config.features.dns.overrides;
    nginx = {
      enable = true;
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
      {features.sanctum-dns.dnsHost = lib.mkForce null;}
      {features.sanctum-dns.dnsHost = lib.mkForce "unknown";}
      {networking.lan = lib.mkForce (slade.plan // {gateway = "192.168.42.1";});}
      {features.dns.overrides."example.org" = "unknown";}
      {features.dns.overrides."bad'.example.org" = "gru";}
      {features.dns.overrides."*.example.org" = "gru";}
      {features.dns.overrides."slade.lan" = "gru";}
      {hardware.device = lib.mkForce "other";}
      {features.wifi.channel5g = lib.mkForce 6;}
      {features.wifi.ssid = lib.mkForce "invalid'";}
      {features.firewall.forwards.unknown.tcp = [10000];}
      {features.firewall.forwards.gru.tcp = [80];}
      {features.firewall.forwards.gru.tcp = [65536];}
      {firmware.packages = lib.mkForce ["dropbear"];}
    ];
    mkPlan = import ../lib/lan-plan.nix {inherit lib;};
    alternate = dnsFixture nginx {
      networking.lan = lib.mkForce (mkPlan ((import ../profiles/home-lan.nix) // {subnet = 42;}));
      features.dns.overrides."work.example.org" = "gru";
    };
    changed = evaluate {
      features.wifi.ssid = lib.mkForce "fixture";
      features.firewall.forwards.gru.tcp = [10000];
      features.dhcp.leaseHours = lib.mkForce 8;
      features.dns.overrides."example.org" = "gru";
      features.dns.domain = lib.mkForce "house";
      firmware.packages = ["kmod-wireguard"];
    };
  in {
    checks.openwrt-slade = assert lib.all (changes: !(builtins.tryEval (evaluate changes)).success) invalid;
    assert !(self.nixosConfigurations ? slade);
    assert slade.plan.hostname == "slade";
    assert (evaluate {networking.lan = lib.mkForce (import ../profiles/home-lan.nix);}).plan == slade.plan;
    assert withoutDNS.config.features.dns.overrides == {};
    assert dnsRecords (nginx // {enable = false;}) == {};
    assert dnsRecords (nginx // {sshOverTls.enable = false;}) == records;
    assert dnsRecords nginx == records // {"ssh.example.org" = "tai-lung";};
    assert (evaluateWith (isolated data) {features.sanctum-dns.enable = lib.mkForce false;}).config.features.dns.overrides == {};
    assert lib.hasInfix "option name 'example.org'\n  option ip '${slade.plan.hosts.gru.ip}'" changed.profile.dhcp;
    assert slade.config.features.dns.overrides.${self.nixosConfigurations.tai-lung.config.sanctum.domain} == "tai-lung";
    assert changed.config.firmware.extraPackages == ["kmod-wireguard"];
    assert lib.hasInfix "option ssid 'fixture'" changed.profile.wireless;
    assert lib.hasInfix "option domain 'house'" changed.profile.dhcp;
    assert lib.hasInfix "option leasetime '8h'" changed.profile.dhcp;
    assert lib.hasInfix "option dest_ip '${slade.plan.hosts.gru.ip}'" changed.profile.firewall;
    assert lib.hasInfix "option dest_port '10000'" changed.profile.firewall;
    assert changed.profile.network == slade.profile.network;
    assert alternate.plan.cidr == "192.168.42.0/24";
    assert !(alternate.config.features.dns.overrides ? "private.example.org");
    assert lib.hasInfix "option name 'public.example.org'\n  option ip '${alternate.plan.hosts.tai-lung.ip}'" alternate.profile.dhcp;
    assert alternate.plan.gateway == "192.168.42.1";
    assert alternate.plan.spare == "192.168.42.5";
    assert alternate.plan.hosts.gru.ip == "192.168.42.3";
    assert alternate.plan.hosts.tai-lung.ip == "192.168.42.2";
    assert lib.hasInfix "option ipaddr '${alternate.plan.gateway}'" alternate.profile.network;
    assert lib.hasInfix "option name 'work.example.org'\n  option ip '${alternate.plan.hosts.gru.ip}'" alternate.profile.dhcp;
    assert lib.hasInfix "option dest_ip '${alternate.plan.hosts.tai-lung.ip}'" alternate.profile.firewall;
      pkgs.runCommand "openwrt-slade-check" {} ''
        test -f ${self.packages.${pkgs.stdenv.hostPlatform.system}.rd05-slade}/etc/config/firewall
        touch "$out"
      '';
  };
}
