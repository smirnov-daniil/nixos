{self, ...}: {
  flake.modules.nixos.appearance = {
    pkgs,
    lib,
    config,
    ...
  }: let
    inherit (config.desktop-session) cursor icons;
    packages = self.packages.${pkgs.stdenv.hostPlatform.system};
  in {
    imports = [./_desktop.nix];
    options.desktop-session = {
      cursor = (import ../../packages/_desktop-settings.nix {inherit pkgs lib;}).cursor;
      icons = {
        package = lib.mkOption {
          type = lib.types.package;
          default = packages.gru-icons;
        };
        name = lib.mkOption {
          type = lib.types.strMatching "[^/\n]+";
          default = icons.package.iconThemeName or (throw "Set desktop-session.icons.name to the directory in the icon package.");
          defaultText = lib.literalExpression "config.desktop-session.icons.package.iconThemeName";
        };
      };
    };

    options.desktop.appearance.enable = lib.mkEnableOption "desktop icons and cursor";
    config = lib.mkIf config.desktop.appearance.enable {
      environment.systemPackages = [cursor.package icons.package];
      desktop-session.environment = {
        XCURSOR_THEME = cursor.name;
        XCURSOR_SIZE = toString cursor.size;
      };
      system.checks = [
        (pkgs.runCommand "desktop-themes" {} ''
          test -d ${cursor.package}/share/icons/${lib.escapeShellArg cursor.name}/cursors || {
            echo "desktop-session.cursor.name must match a cursor directory in the selected package" >&2
            exit 1
          }
          test -f ${icons.package}/share/icons/${lib.escapeShellArg icons.name}/index.theme || {
            echo "desktop-session.icons.name must match an icon theme in the selected package" >&2
            exit 1
          }
          touch "$out"
        '')
      ];
    };
  };
}
