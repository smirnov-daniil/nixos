_: {
  flake.modules.nixos.apps = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.features.apps;
  in {
    options.features.apps.packages = (import ../../packages/_desktop-settings.nix {inherit pkgs lib;}).apps;
    options.features.apps.enable =
      lib.mkEnableOption "graphical applications that are not part of the wrapped CLI environment";

    config = lib.mkIf cfg.enable {
      environment.systemPackages = lib.filter (app: app != null) (builtins.attrValues cfg.packages);
    };
  };
}
