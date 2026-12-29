{
  lib,
  config,
  ...
}: let
  inherit (lib) mkOption types;
  name = types.strMatching "[a-zA-Z0-9_-]+";
  required = ["dnsmasq" "dropbear" "firewall4" "luci" "ucert"];
in {
  config.firmware.packages = lib.mkBefore required;
  options = {
    hardware = lib.genAttrs ["target" "subtarget" "device"] (_: mkOption {type = name;});
    firmware = {
      publicKey = mkOption {type = types.path;};
      configHash = mkOption {type = types.strMatching "[0-9a-f]{64}";};
      packages = mkOption {
        type = types.listOf (types.strMatching "[a-zA-Z0-9][a-zA-Z0-9_+.-]*");
        apply = packages: assert lib.assertMsg (lib.allUnique packages && lib.all (pkg: lib.elem pkg packages) required) "RD05 needs a unique package list including ${lib.concatStringsSep ", " required}"; packages;
      };
      extraPackages = mkOption {
        type = types.listOf types.str;
        readOnly = true;
        default = lib.subtractLists required config.firmware.packages;
      };
    };
  };
}
