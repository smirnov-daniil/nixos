{
  lib,
  modules,
}: let
  evaluated = lib.evalModules {
    class = "openwrt";
    modules =
      [
        ./base/firmware.nix
        ./base/network.nix
        ./features/wifi.nix
        ./features/firewall.nix
        ./features/dhcp.nix
        ./features/dns.nix
        ./features/ssh.nix
      ]
      ++ modules;
  };
  config =
    evaluated.config
    // {
      features = removeAttrs evaluated.config.features ["sanctum-dns"];
    };
  plan = config.networking.lan // {leaseHours = config.features.dhcp.leaseHours;};
  profile = import ../packages/rd05/_home-profile.nix {inherit lib plan config;};
in
  assert lib.assertMsg (config.networking.hostName == plan.hostname) "OpenWrt hostname differs from LAN plan";
  assert lib.assertMsg (config.hardware
    == {
      target = "realtek";
      subtarget = "rtl8197f";
      device = "xiaomi_r4_rd05";
    }) "Unsupported OpenWrt board";
    builtins.deepSeq evaluated.config (builtins.deepSeq profile {inherit config plan profile;})
