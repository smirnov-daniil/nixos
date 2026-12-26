{self, ...}: {
  flake.nixosModules.display-mirror = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.features.display-mirror;

    # wl-mirror runs as a transient user unit so the laptop-only profile can
    # stop it; otherwise niri moves it onto the internal screen on unplug.
    mirror = pkgs.writeShellApplication {
      name = "display-mirror";
      runtimeInputs = [
        config.systemd.package
        pkgs.jq
        pkgs.niri
      ];
      text = ''
        source=${lib.escapeShellArg cfg.internalOutput}
        systemctl --user stop display-mirror.service 2>/dev/null || true
        [ "''${1:-}" = stop ] && exit 0

        target=$(niri msg --json outputs | jq -r --arg source "$source" 'keys[] | select(. != $source)' | head -n1)
        [ -n "$target" ] || exit 0
        exec systemd-run --user --unit=display-mirror --collect \
          ${lib.getExe pkgs.wl-mirror} --fullscreen-output "$target" "$source"
      '';
    };

    # The first matching profile wins on hotplug, so a new external output is
    # mirrored; `extend` and `external` are only reached through
    # `kanshictl switch`. While mirroring, the external output is parked away
    # from the internal one: niri only moves the cursor between adjacent
    # outputs. `external` does not mirror at all: wl-mirror cannot capture a
    # disabled output, and niri moves the workspaces to the remaining one.
    kanshiConfig = pkgs.writeText "kanshi-config" ''
      profile laptop {
        output ${cfg.internalOutput} enable position 0,0
        exec ${lib.getExe mirror} stop
      }

      profile mirror {
        output ${cfg.internalOutput} enable position 0,0
        output * enable position 10000,0
        exec ${lib.getExe mirror}
      }

      profile extend {
        output ${cfg.internalOutput} enable position 0,0
        output * enable position ${cfg.extendedPosition}
        exec ${lib.getExe mirror} stop
      }

      profile external {
        output ${cfg.internalOutput} disable
        output * enable position 0,0
        exec ${lib.getExe mirror} stop
      }
    '';

    kanshi = pkgs.writeShellApplication {
      name = "kanshi-session";
      text = ''
        exec ${lib.getExe pkgs.kanshi} --config ${kanshiConfig}
      '';
    };

    displayMode = pkgs.writeShellApplication {
      name = "display-mode";
      runtimeInputs = [pkgs.kanshi];
      text = ''
        profile=''${1:-toggle}
        if [ "$profile" = toggle ]; then
          if [ "$(kanshictl status)" = "Current profile: mirror" ]; then
            profile=extend
          else
            profile=mirror
          fi
        fi
        exec kanshictl switch "$profile"
      '';
    };
  in {
    imports = [self.nixosModules.preferences];

    options.features.display-mirror = {
      enable = lib.mkEnableOption "mirroring the internal screen to any single external output";

      shortcut = lib.mkOption {
        type = lib.types.nullOr lib.types.nonEmptyStr;
        default = (import ../../packages/_desktop-keys.nix {inherit lib;}).mirror.niri;
      };
      internalOutput = lib.mkOption {
        type = lib.types.str;
        default = "eDP-1";
        description = "Connector name of the screen that is mirrored.";
      };

      extendedPosition = lib.mkOption {
        type = lib.types.str;
        default = "1920,0";
        description = "kanshi position of the external output when extending instead of mirroring.";
      };
    };

    config = lib.mkIf cfg.enable {
      desktop-session.niri.autostart = [kanshi];
      desktop-session.niri.binds = lib.optionalAttrs (cfg.shortcut != null) {
        "${cfg.shortcut}".spawn = [(lib.getExe displayMode)];
      };
      environment.systemPackages = [
        mirror
        displayMode
      ];
    };
  };
}
