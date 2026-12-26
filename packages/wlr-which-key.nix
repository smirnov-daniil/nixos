{
  inputs,
  self,
  lib,
  ...
}: let
  inherit (import ../profiles/appearance.nix) fonts;
  inherit (import ../lib/theme.nix self.theme) colors;
  mkWhichKey = pkgs: menu:
    (self.wrappersModules.which-key.apply {
      inherit pkgs;
      settings = {
        inherit menu;

        font = "${fonts.mono} 12";
        background = colors.background;
        color = self.theme.base06;
        border = self.theme.base0F;
        separator = " ➜ ";
        border_width = 2;
        corner_r = 15;
        padding = 15;
        rows_per_column = 5;
        column_padding = 25;

        anchor = "bottom-right";
        margin_right = 0;
        margin_bottom = 5;
        margin_left = 5;
        margin_top = 0;
      };
    }).wrapper;
in {
  flake.mkWhichKeyExe = pkgs: menu: lib.getExe (mkWhichKey pkgs menu);

  flake.wrappersModules.which-key = inputs.wrappers.lib.wrapModule (
    {
      config,
      lib,
      ...
    }: let
      yamlFormat = config.pkgs.formats.yaml {};
    in {
      options = {
        settings = lib.mkOption {
          inherit (yamlFormat) type;
        };
      };

      config = {
        package = config.pkgs.wlr-which-key;

        args = [
          (toString (yamlFormat.generate "config.yaml" config.settings))
        ];
      };
    }
  );
}
