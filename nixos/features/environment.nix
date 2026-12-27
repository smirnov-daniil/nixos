{
  self,
  inputs,
  ...
}: {
  flake.nixosModules.environment = {
    imports = [self.modules.nixos.environment];
    features.environment.enable = true;
  };
  flake.modules.nixos.environment = {
    pkgs,
    config,
    lib,
    ...
  }: let
    packages = self.packages.${pkgs.stdenv.hostPlatform.system};
    defaultEditor = (import ../../packages/environment/_editors.nix).default packages;
    editor = config.environment.editorPackage;
    inherit (config.preferences.user) fullname;
    bundle = import ../../packages/environment/_bundle.nix {
      inherit pkgs packages editor fullname;
      inherit (inputs.wrappers.lib) wrapPackage;
    };
    selected = config.environment.bundleShell;
  in {
    imports = [
      self.modules.nixos.user-account
    ];

    options.features.environment.enable = lib.mkEnableOption "the primary user's CLI bundle";
    options.environment.bundleShell = lib.mkOption {
      type = lib.types.package;
      default = packages.zsh;
      description = "Shell to wrap with the CLI tools.";
    };
    options.environment.editorPackage = lib.mkOption {
      type = lib.types.package;
      default = defaultEditor;
      description = "Editor exposed as EDITOR by the CLI bundle.";
    };
    options.environment.shellPackage = lib.mkOption {
      type = lib.types.package;
      default =
        if selected == packages.zsh && editor == defaultEditor && fullname == (import ../../profiles/author.nix).fullname
        then packages.environment
        else bundle.wrapShell selected;
      description = "Complete login shell package. An explicit value bypasses the CLI bundle.";
    };

    config = lib.mkIf config.features.environment.enable {
      features.user-account.enable = true;
      users.users.${config.preferences.user.name}.shell = config.environment.shellPackage;
    };
  };
}
