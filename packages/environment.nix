{inputs, ...}: {
  perSystem = {
    pkgs,
    lib,
    self',
    ...
  }: let
    inherit (self') packages;
    bundle = fullname: nh:
      import ./environment/_bundle.nix {
        inherit pkgs packages fullname nh;
        inherit (inputs.wrappers.lib) wrapPackage;
      };
    author = (import ../profiles/author.nix).fullname;
    environment = {
      shell ? packages.zsh,
      editor ? packages.kakoune,
      fullname ? author,
      nh ? packages.nh,
    }:
      (bundle fullname nh).wrapShell shell editor
      // {inherit shell editor;};
  in {
    packages = {
      environment = lib.makeOverridable environment {};
      completions = (bundle author packages.nh).completions;
    };
  };
}
