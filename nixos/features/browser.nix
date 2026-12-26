{self, ...}: {
  flake.nixosModules.browser = {
    pkgs,
    lib,
    config,
    ...
  }: let
    roles = import ../../packages/_desktop-roles.nix {inherit lib;};
    packages = self.packages.${pkgs.stdenv.hostPlatform.system};
    defaults = roles.select {inherit pkgs packages;} {};
    package = config.desktop-session.browserPackage;
    browser = roles.browser package;
  in {
    imports = [
      (lib.mkAliasOptionModule ["programs" "zen-browser" "package"] ["desktop-session" "browserPackage"])
    ];
    options.desktop-session.browserPackage = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = defaults.browserPackage;
    };
    config.environment = lib.mkIf (browser != null) {
      systemPackages = [package];
      sessionVariables.BROWSER = browser.exe;
    };
  };
}
