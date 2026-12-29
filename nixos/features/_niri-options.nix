{lib, ...}: {
  options.desktop-session.niri = {
    autostart = import ./_session-startup.nix lib;
    # Merged into the wrapped niri binds, so features can add their own keys.
    inherit (import ../../packages/niri/_options.nix lib) binds renderDrmDevice;
  };
}
