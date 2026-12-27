{
  flake.modules.nixos.panel = {lib, ...}: {
    options.desktop = {
      panel.provider = lib.mkOption {
        type = lib.types.unique {message = "Select only one panel.";} (lib.types.nullOr ((import ../../packages/_panel.nix lib).type));
        default = null;
      };
      notifications.external = lib.mkOption {
        type = lib.types.unique {message = "Select only one external notification server.";} (lib.types.nullOr lib.types.package);
        default = null;
      };
    };
  };
}
