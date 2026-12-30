{inputs, ...}: {
  perSystem = {
    pkgs,
    lib,
    self',
    ...
  }: let
    inherit (self') packages;
    environment = {
      shell ? packages.zsh,
      editor ? packages.kakoune,
      ...
    } @ args: let
      cli = import ./environment/_bundle.nix ((removeAttrs args ["shell" "editor"])
        // {
          inherit pkgs packages;
          inherit (inputs.wrappers.lib) wrapPackage;
        });
    in
      cli.wrapShell shell editor // {inherit shell editor;};
  in {
    packages.environment = lib.makeOverridable environment {};
  };
}
