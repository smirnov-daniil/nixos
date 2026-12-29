{
  lib,
  config,
  ...
}: let
  mkPlan = import ../../lib/lan-plan.nix {inherit lib;};
  normalize = lan:
    if !(lan ? gateway)
    then mkPlan lan
    else let
      plan = mkPlan {
        inherit (lan) hostname subnet dhcpStart dhcpLimit leaseHours;
        spare = lib.toInt (lib.last (lib.splitString "." lan.spare));
        hosts = lib.mapAttrs (_: host: removeAttrs host ["ip"]) lan.hosts;
      };
    in
      assert lib.assertMsg (lan == plan) "OpenWrt LAN addresses differ from the subnet plan"; plan;
in {
  options.networking = {
    hostName = lib.mkOption {
      type = lib.types.strMatching "[a-z][a-z0-9-]*";
      default = config.networking.lan.hostname;
    };
    lan = lib.mkOption {
      type = lib.types.attrs;
      apply = normalize;
    };
    wan = lib.mkOption {
      type = lib.types.enum ["dhcp"];
      default = "dhcp";
    };
  };
}
