{lib, ...}: let
  autostart = lib.mkOption {
    type = lib.types.listOf (lib.types.either lib.types.str lib.types.package);
    default = [];
  };
in {
  options.desktop-session = {
    inherit autostart;
    niri.autostart = autostart;
    niri.renderDrmDevice = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
    };
    # Merged into the wrapped niri binds, so features can add their own keys.
    niri.binds = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = {};
    };
  };
}
