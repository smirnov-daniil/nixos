{self, ...}: {
  flake.nixosModules.user-wheel = {
    config,
    lib,
    ...
  }: {
    imports = [self.nixosModules.user-account ./_user-groups.nix];

    user-environment.extraGroups = ["wheel"] ++ lib.optional config.networking.networkmanager.enable "networkmanager";
  };
}
