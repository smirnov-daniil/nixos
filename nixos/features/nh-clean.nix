{self, ...}: {
  flake.nixosModules.nh-clean = {
    pkgs,
    lib,
    ...
  }: {
    imports = [(lib.mkAliasOptionModule ["user-environment" "nhPackage"] ["programs" "nh" "package"])];

    programs.nh = {
      enable = true;
      package = lib.mkOverride ((lib.mkOptionDefault null).priority - 1) self.packages.${pkgs.stdenv.hostPlatform.system}.nh;
      clean = {
        enable = true;
        extraArgs = "--keep 5 --keep-since 7d";
      };
    };
  };
}
