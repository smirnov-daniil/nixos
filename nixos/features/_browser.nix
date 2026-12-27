{
  self,
  name,
  package,
}: {
  lib,
  config,
  ...
}: let
  cfg = config.desktop.${name};
in {
  imports = [self.modules.nixos.browser (import ./_desktop-package.nix name package)];
  config.desktop.browser = lib.mkIf cfg.primary cfg.package;
}
