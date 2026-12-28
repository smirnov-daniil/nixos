{
  flake.modules.nixos.browser = {
    config,
    lib,
    ...
  }: let
    browser = config.desktop.browser;
  in {
    imports = [./_desktop.nix];
    options.desktop.browser = lib.mkOption {
      type = lib.types.unique {message = "Select only one primary browser.";} (lib.types.nullOr lib.types.package);
      default = null;
    };
    config.desktop-session.environment.BROWSER = lib.mkIf (browser != null) (lib.getExe browser);
  };
}
