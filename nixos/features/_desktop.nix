{lib, ...}: {
  options.desktop.enable = lib.mkEnableOption "managed Wayland sessions";
}
