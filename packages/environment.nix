{inputs, ...}: {
  perSystem = {
    pkgs,
    lib,
    self',
    ...
  }: let
    inherit (self') packages;
    bundle = fullname:
      import ./environment/_bundle.nix {
        inherit pkgs packages fullname;
        inherit (inputs.wrappers.lib) wrapPackage;
      };
    author = (import ../profiles/author.nix).fullname;
    environment = {
      shell ? packages.zsh,
      editor ? packages.kakoune,
      fullname ? author,
    }:
      (bundle fullname).wrapShell shell editor
      // {inherit shell editor;};
  in {
    packages = {
      environment = lib.makeOverridable environment {};
      completions = (bundle author).completions;
    };
  };
}
