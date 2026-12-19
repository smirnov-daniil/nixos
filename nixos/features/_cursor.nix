{
  pkgs,
  lib,
  config,
  ...
}: let
  inherit (config.desktop-session) cursor;
in {
  options.desktop-session.cursor = (import ../../packages/_desktop-settings.nix {inherit pkgs lib;}).cursor;
  config.environment = {
    systemPackages = [cursor.package];
    sessionVariables = {
      XCURSOR_THEME = cursor.name;
      XCURSOR_SIZE = toString cursor.size;
    };
  };
}
