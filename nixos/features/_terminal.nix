{
  self,
  name,
  package,
  execArgs,
}: {
  lib,
  config,
  ...
}: let
  cfg = config.desktop.${name};
in {
  imports = [self.modules.nixos.terminal (import ./_desktop-package.nix name package)];
  options.desktop.${name}.execArgs = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = execArgs;
  };
  config.desktop.terminal = lib.mkIf cfg.primary {inherit (cfg) package execArgs;};
}
