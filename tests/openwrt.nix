{
  self,
  lib,
  ...
}: {
  perSystem = {pkgs, ...}: let
    inherit (self.openwrtConfigurations) slade;
    data = import ../hosts/slade;
    fromData = import ../hosts/slade/configuration.nix {
      inherit lib;
      inherit (self) nixosConfigurations;
    };
    evaluateWith = configuration: changes:
      import ../openwrt {
        inherit lib;
        modules = [self.openwrtModules.slade-hardware configuration changes];
      };
    evaluate = evaluateWith self.openwrtModules.slade-configuration;
    evaluateData = changes: evaluateWith (fromData (lib.recursiveUpdate data changes)) {};
    withoutDNS = evaluateData {
      modules = ["home-lan"];
      local.dnsHost = null;
    };
    dnsRecords = nginx: let
      service = name: {
        enable = true;
        domain = "${name}.example.org";
        allowedNetworks = [];
      };
      configuration =
        import ../hosts/slade/configuration.nix {
          inherit lib;
          nixosConfigurations.tai-lung.config = {
            services.nginx.virtualHosts = lib.genAttrs ["public.example.org" "disabled.example.org"] (_: {});
            sanctum = {
              inherit nginx;
              domain = "example.org";
              services = {
                public = service "public";
                disabled = service "disabled" // {enable = false;};
                missing = service "missing";
              };
            };
          };
        }
        data;
    in
      (evaluateWith configuration {}).config.features.dns.overrides;
    nginx = {
      enable = true;
      sshOverTls = {
        enable = true;
        domain = "ssh.example.org";
      };
    };
    public = {
      "example.org" = "tai-lung";
      "public.example.org" = "tai-lung";
    };
    invalidData = [
      {platform = "nixos";}
      {profiles = ["unknown"];}
      {modules = ["home-lan" "sanctum-dns" "home-lan"];}
      {modules = ["home-lan" "sanctum-dns" "../unknown"];}
      {modules = ["sanctum-dns"];}
      {local.adminKey = "../admin";}
      {local.firmwareKey = "admin";}
      {local.dnsHost = "gru";}
      {settings.imports = [];}
      {settings._module.args.spoof = true;}
      {settings.networking.lan.hostname = "bad";}
      {settings.features.dns.overrides = {};}
      {settings.features.ssh.authorizedKey = "other";}
      {
        settings.features.wifi.ssid = {
          _type = "override";
          priority = 1;
          content = "other";
        };
      }
      {
        settings.firmware.packages = [
          {
            _type = "merge";
            contents = [];
          }
        ];
      }
    ];
    invalid = [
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
    alternate = evaluate {
      networking.lan = lib.mkForce (mkPlan ((import ../profiles/home-lan.nix) // {subnet = 42;}));
      features.dns.overrides."example.org" = "gru";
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
    assert lib.all (changes: !(builtins.tryEval (evaluateData changes)).success) invalidData;
    assert !(self.nixosConfigurations ? slade);
    assert slade.plan.hostname == "slade";
    assert (evaluate {networking.lan = lib.mkForce (import ../profiles/home-lan.nix);}).plan == slade.plan;
    assert withoutDNS.config.features.dns.overrides == {};
    assert dnsRecords (nginx // {enable = false;}) == {};
    assert dnsRecords (nginx // {sshOverTls.enable = false;}) == public;
    assert dnsRecords nginx == public // {"ssh.example.org" = "tai-lung";};
    assert (evaluateData {settings.features.wifi.ssid = "fixture";}).config.features.wifi.ssid == "fixture";
    assert lib.hasInfix "option name 'example.org'\n  option ip '${slade.plan.hosts.gru.ip}'" changed.profile.dhcp;
    assert lib.all (name: slade.config.features.dns.overrides."${name}.ssmirnovd.online" == "tai-lung") ["jellyfin" "split" "music" "remote" "home" "updaterr" "terminal"];
    assert changed.config.firmware.extraPackages == ["kmod-wireguard"];
    assert lib.hasInfix "option ssid 'fixture'" changed.profile.wireless;
    assert lib.hasInfix "option domain 'house'" changed.profile.dhcp;
    assert lib.hasInfix "option leasetime '8h'" changed.profile.dhcp;
    assert lib.hasInfix "option dest_ip '${slade.plan.hosts.gru.ip}'" changed.profile.firewall;
    assert lib.hasInfix "option dest_port '10000'" changed.profile.firewall;
    assert changed.profile.network == slade.profile.network;
    assert alternate.plan.cidr == "192.168.42.0/24";
    assert lib.all (name: !(builtins.hasAttr "${name}.ssmirnovd.online" alternate.config.features.dns.overrides)) ["home" "updaterr" "terminal"];
    assert lib.hasInfix "option name 'jellyfin.ssmirnovd.online'\n  option ip '${alternate.plan.hosts.tai-lung.ip}'" alternate.profile.dhcp;
    assert alternate.plan.gateway == "192.168.42.1";
    assert alternate.plan.spare == "192.168.42.5";
    assert alternate.plan.hosts.gru.ip == "192.168.42.3";
    assert alternate.plan.hosts.tai-lung.ip == "192.168.42.2";
    assert lib.hasInfix "option ipaddr '${alternate.plan.gateway}'" alternate.profile.network;
    assert lib.hasInfix "option name 'example.org'\n  option ip '${alternate.plan.hosts.gru.ip}'" alternate.profile.dhcp;
    assert lib.hasInfix "option dest_ip '${alternate.plan.hosts.tai-lung.ip}'" alternate.profile.firewall;
      pkgs.runCommand "openwrt-slade-check" {} ''
        test -f ${self.packages.${pkgs.stdenv.hostPlatform.system}.rd05-slade}/etc/config/firewall
        touch "$out"
      '';
  };
}
