{
  self,
  lib,
  ...
}: {
  perSystem = {pkgs, ...}: let
    inherit (self.openwrtConfigurations) slade;
    evaluate = changes:
      import ../openwrt {
        inherit lib;
        modules = with self.openwrtModules; [slade-hardware slade-configuration changes];
      };
    invalid = [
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
