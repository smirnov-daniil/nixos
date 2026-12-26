{
  lib,
  cursor,
  keyboard,
  shortcuts,
  extraBinds,
  renderDrmDevice,
  autostart,
  commands,
  activeColor,
  xwaylandSatellite,
}: let
  keys = import ../_desktop-keys.nix {inherit lib;};
in
  {
    prefer-no-csd = {};

    # Was a home-manager leftover in ~/.local/share/icons; the theme now
    # comes from the flake (vanilla-dmz in nixos/features/gtk.nix).
    cursor = {
      xcursor-theme = cursor.name;
      xcursor-size = cursor.size;
    };

    input = {
      mod-key = keyboard.modifier;
      mod-key-nested = keyboard.modifier;
      focus-follows-mouse = {};

      keyboard = {
        xkb = {
          layout = keyboard.layout;
          # Layout switching is a niri bind (Mod+Space below), not an xkb option: an
          # xkb toggle still forwards the space to the focused window.
          options = keyboard.options;
        };
        repeat-rate = keyboard.repeatRate;
        repeat-delay = keyboard.repeatDelay;
      };

      touchpad = {
        natural-scroll = {};
        tap = {};
      };

      mouse = {
        accel-profile = "flat";
      };
    };

    binds = keys.bind {
      compositor = "niri";
      inherit shortcuts commands;
      inherit (keyboard) modifier;
      extra = extraBinds;
    };

    layout = {
      gaps = 5;

      focus-ring = {
        width = 2;
        active-color = activeColor;
      };
    };

    workspaces = lib.genAttrs keys.workspaceNames (_: {layout.gaps = 5;});

    # wl-mirror fullscreens itself on the external output; keep keyboard
    # focus on the screen being mirrored.
    window-rules = [
      {
        matches = [{app-id = "^at\\.yrlf\\.wl_mirror$";}];
        open-focused = false;
      }
    ];

    xwayland-satellite.path = xwaylandSatellite;

    spawn-at-startup = autostart;
  }
  // lib.optionalAttrs (renderDrmDevice != null) {
    debug.render-drm-device = renderDrmDevice;
  }
