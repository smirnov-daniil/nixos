lib: let
  inherit (lib) types mkOption;
  inherit (import ./_desktop-keys.nix {inherit lib;}) panelActions;
  argv = types.nonEmptyListOf types.str;
in {
  check = panel: server: {
    assertion = panel != null && panel.notifications != (server != null);
    message = "Select a panel and exactly one notification server (panel or external).";
  };
  type = types.submodule {
    options = {
      package = mkOption {type = types.package;};
      lock = mkOption {type = types.package;};
      notifications = mkOption {
        type = types.bool;
        default = false;
      };
      menu = mkOption {
        type = types.nullOr argv;
        default = null;
      };
      commands = mkOption {
        type = types.addCheck (types.attrsOf argv) (commands: lib.all (name: lib.elem name panelActions) (builtins.attrNames commands));
        default = {};
      };
    };
  };
}
