{self, ...}: {
  flake.nixosModules.user-wheel = {
    config,
    lib,
    ...
  }: {
    imports = [self.nixosModules.user-account ./_user-groups.nix];

    user-environment.extraGroups = import ./_wheel-groups.nix {inherit config lib;};
  };
}
