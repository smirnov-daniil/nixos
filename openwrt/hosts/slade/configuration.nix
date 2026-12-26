{
  lib,
  nixosConfigurations,
}: {
  platform,
  profiles,
  modules,
  local,
  settings,
}: let
  validate = import ../../../lib/settings.nix {inherit lib;};
  direct =
    validate [
      "networking.wan"
      "firmware.packages"
      "firmware.configHash"
      "features.wifi.ssid"
      "features.wifi.country"
      "features.wifi.channel2g"
      "features.wifi.channel5g"
      "features.wifi.passwordSecret"
      "features.dns.domain"
      "features.firewall.wanPolicy"
      "features.firewall.forwards.tai-lung.tcp"
      "features.ssh.passwordAuthentication"
    ]
    settings;
  bind = {
    adminKey,
    firmwareKey,
    dnsHost ? null,
  }:
    assert lib.assertMsg (adminKey == "admin") "Unknown Slade local.adminKey";
    assert lib.assertMsg (firmwareKey == "firmware") "Unknown Slade local.firmwareKey";
    assert lib.assertMsg (dnsHost
      == (
        if lib.elem "sanctum-dns" modules
        then "tai-lung"
        else null
      )) "Invalid Slade local.dnsHost"; {
      features.ssh.authorizedKey = ../../../packages/rd05/slade/admin.pub;
      firmware.publicKey = ../../../packages/rd05/slade/firmware.pub;
    };
  components = {
    home-lan = {config, ...}: {
      networking = {
        lan = import ../../../lib/lan-plan.nix {inherit lib;} (import ../../../profiles/home-lan.nix);
        hostName = "slade";
      };
      features.dhcp.leaseHours = config.networking.lan.leaseHours;
    };
    sanctum-dns = import ../../features/_sanctum-dns.nix {
      host = local.dnsHost;
      server = nixosConfigurations.${local.dnsHost}.config;
    };
  };
in
  assert lib.assertMsg (platform == "openwrt" && profiles == []) "Invalid Slade platform or profiles";
  assert lib.assertMsg (lib.allUnique modules && lib.elem "home-lan" modules) "Invalid Slade modules"; {
    imports = [direct (bind local)] ++ map (name: components.${name} or (throw "Unknown Slade module: ${name}")) modules;
  }
