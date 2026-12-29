{
  lib,
  config,
  ...
}: let
  inherit (lib) mkOption types;
  destination = types.submodule {
    options.tcp = mkOption {type = types.listOf types.port;};
  };
  valid = forwards:
    lib.all (host: builtins.hasAttr host config.networking.lan.hosts) (builtins.attrNames forwards)
    && lib.allUnique (lib.concatMap (rule: rule.tcp) (builtins.attrValues forwards));
in {
  options.features.firewall = {
    wanPolicy = mkOption {
      type = types.enum ["DROP"];
      default = "DROP";
    };
    forwards = mkOption {
      type = types.attrsOf destination;
      apply = forwards: assert lib.assertMsg (valid forwards) "OpenWrt forwards require known LAN hosts and unique external ports"; forwards;
      default = {};
    };
  };
}
