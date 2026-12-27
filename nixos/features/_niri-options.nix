{lib, ...}: {
  options.desktop-session.niri = {
    autostart = import ./_session-startup.nix lib;
    renderDrmDevice = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
    };
    # Merged into the wrapped niri binds, so features can add their own keys.
    binds = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = {};
    };
  };
}
