{self, ...}: {
  flake.nixosModules.user-environment = {lib, ...}: {
    imports = [
      self.nixosModules.environment
      self.nixosModules.nh-clean
      ./_user-groups.nix
      (lib.mkAliasOptionModule ["user-environment" "nhPackage"] ["programs" "nh" "package"])
    ];
  };
}
