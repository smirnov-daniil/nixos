name: package: {
  lib,
  config,
  pkgs,
  ...
}: let
  cfg = config.desktop.${name};
in {
  options.desktop.${name} = {
    primary = lib.mkEnableOption "${name} as the primary application";
    enable = lib.mkOption {
      type = lib.types.bool;
      default = cfg.primary;
      description = "Install ${name} in the system profile.";
    };
    package = lib.mkOption {
      type = lib.types.package;
      default = package pkgs;
    };
  };
  config.environment.systemPackages = lib.mkIf cfg.enable [cfg.package];
}
