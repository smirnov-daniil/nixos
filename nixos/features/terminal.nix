{
  flake.modules.nixos.terminal = {
    config,
    lib,
    ...
  }: let
    cfg = config.desktop.terminal;
    roles = import ../../packages/_desktop-roles.nix {inherit lib;};
  in {
    imports = [./_desktop.nix];
    options.desktop.terminal = lib.mkOption {
      type = lib.types.unique {message = "Select only one primary terminal.";} (lib.types.nullOr (lib.types.submodule {
        options = {
          package = lib.mkOption {type = lib.types.package;};
          execArgs = lib.mkOption {type = lib.types.listOf lib.types.str;};
        };
      }));
      default = null;
      apply = value:
        if value == null
        then null
        else value // roles.terminal (lib.getExe value.package) value.execArgs;
    };
    config.desktop-session.environment = lib.mkIf (cfg != null) {
      TERMINAL = cfg.exe;
      FLAKE_TERMINAL_COMMAND = lib.escapeShellArgs cfg.command;
    };
  };
}
