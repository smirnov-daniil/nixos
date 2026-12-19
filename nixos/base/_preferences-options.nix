{lib, ...}: {
  imports = [
    (lib.mkAliasOptionModule ["preferences" "hostname"] ["networking" "hostName"])
  ];
  options.preferences = {
    autostart = lib.mkOption {
      type = lib.types.listOf (lib.types.either lib.types.str lib.types.package);
      default = [];
    };
    niri.autostart = lib.mkOption {
      type = lib.types.listOf (lib.types.either lib.types.str lib.types.package);
      default = [];
    };
    niri.renderDrmDevice = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
    };
    # Merged into the wrapped niri binds, so features can add their own keys.
    niri.binds = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = {};
    };
    user = {
      name = lib.mkOption {
        type = lib.types.str;
        default = "ds2";
      };
      fullname = lib.mkOption {
        type = lib.types.str;
        default = "Daniil Smirnov";
      };
      email = lib.mkOption {
        type = lib.types.str;
        default = "dsmirnov.ds2+github@yandex.com";
      };
    };
  };
}
