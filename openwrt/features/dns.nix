{
  lib,
  config,
  ...
}: let
  inherit (config.networking) lan;
  valid = fqdn: host: let
    labels = lib.splitString "." fqdn;
  in
    builtins.hasAttr host lan.hosts
    && builtins.stringLength fqdn <= 253
    && builtins.length labels >= 2
    && lib.last labels != config.features.dns.domain
    && lib.all (label: builtins.match "[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?" label != null) labels;
in {
  options.features.dns = {
    domain = lib.mkOption {type = lib.types.strMatching "[a-z][a-z0-9-]{0,62}";};
    overrides = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = {};
      apply = records: assert lib.assertMsg (lib.all (name: valid name records.${name}) (builtins.attrNames records)) "OpenWrt DNS overrides require exact names outside the LAN domain and known LAN hosts"; records;
    };
  };
}
