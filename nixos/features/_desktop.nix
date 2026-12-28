{lib, ...}: {
  options.desktop-session.environment = lib.mkOption {
    type = lib.types.attrsOf lib.types.str;
    internal = true;
    default = {};
  };
  options.desktop.enable = lib.mkEnableOption "managed Wayland sessions";
}
