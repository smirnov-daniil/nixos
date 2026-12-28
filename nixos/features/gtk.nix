{self, ...}: {
  flake.modules.nixos.gtk = {
    pkgs,
    config,
    lib,
    ...
  }: let
    inherit (config.desktop-session) cursor icons gtkTheme;
    package = pkgs.gruvbox-gtk-theme.override {
      colorVariants = ["dark"];
      sizeVariants = ["standard"];
      themeVariants = ["green"];
      tweakVariants = ["medium" "macos"];
    };

    gtksettings = lib.generators.toINI {} {
      Settings = {
        gtk-icon-theme-name = icons.name;
        gtk-theme-name = gtkTheme.name;
        gtk-cursor-theme-name = cursor.name;
        gtk-cursor-theme-size = cursor.size;
      };
    };
  in {
    imports = [./_desktop.nix self.modules.nixos.appearance];
    options.desktop-session.gtkTheme = {
      package = lib.mkOption {
        type = lib.types.package;
        default = package;
      };
      name = lib.mkOption {
        type = lib.types.strMatching "[^/\n]+";
        default = (import ../../profiles/appearance.nix).gtk;
      };
    };

    config = lib.mkIf config.desktop.enable {
      desktop.appearance.enable = true;
      xdg.portal = {
        enable = lib.mkDefault true;
        extraPortals = lib.mkIf config.xdg.portal.enable [pkgs.xdg-desktop-portal-gtk];
      };
      system.checks = [
        (pkgs.runCommand "gtk-theme" {} ''
          test -d ${gtkTheme.package}/share/themes/${lib.escapeShellArg gtkTheme.name} || {
            echo "desktop-session.gtkTheme.name must match a theme in the selected package" >&2
            exit 1
          }
          touch "$out"
        '')
      ];
      environment = {
        etc = {
          "xdg/gtk-3.0/settings.ini".text = gtksettings;
          "xdg/gtk-4.0/settings.ini".text = gtksettings;
        };
      };

      desktop-session.environment = {
        GTK_THEME = gtkTheme.name;
      };

      programs = {
        dconf = {
          enable = lib.mkDefault true;
          profiles = {
            user = {
              databases = [
                {
                  lockAll = false;
                  settings = {
                    "org/gnome/desktop/interface" = {
                      gtk-theme = gtkTheme.name;
                      icon-theme = icons.name;
                      cursor-theme = cursor.name;
                      cursor-size = lib.gvariant.mkInt32 cursor.size;
                      color-scheme = "prefer-dark";
                    };
                  };
                }
              ];
            };
          };
        };
      };

      environment.systemPackages = [
        gtkTheme.package

        pkgs.gtk3
        pkgs.gtk4
      ];
    };
  };
}
