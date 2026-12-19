{self, ...}: {
  flake.nixosModules.zen-browser = {
    pkgs,
    lib,
    config,
    ...
  }: let
    browser = config.desktop-session.browserPackage;
  in {
    imports = [
      (lib.mkAliasOptionModule ["programs" "zen-browser" "package"] ["desktop-session" "browserPackage"])
    ];
    options.desktop-session.browserPackage = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.zen-browser-plain;
    };
    config.environment = lib.mkIf (browser != null) {
      systemPackages = [browser];
      sessionVariables.BROWSER = lib.getExe browser;
    };
  };
}
