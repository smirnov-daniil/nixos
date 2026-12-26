{inputs, ...}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    bundle = import ./environment/_bundle.nix {
      inherit pkgs;
      inherit (self') packages;
      inherit (inputs.wrappers.lib) wrapPackage;
    };
  in {
    packages = {
      environment = bundle.wrapShell self'.packages.zsh;
      inherit (bundle) completions;
    };
  };
}
