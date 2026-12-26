{
  self,
  inputs,
  ...
}: {
  flake.nixosModules.environment = {
    pkgs,
    config,
    lib,
    ...
  }: let
    packages = self.packages.${pkgs.stdenv.hostPlatform.system};
    defaultEditor = (import ../../packages/environment/_editors.nix).default packages;
    editor = config.environment.editorPackage;
    bundle = import ../../packages/environment/_bundle.nix {
      inherit pkgs packages editor;
      inherit (inputs.wrappers.lib) wrapPackage;
    };
    selected = config.environment.bundleShell;
  in {
    imports = [
      self.nixosModules.user-account
      (lib.mkAliasOptionModule ["user-environment" "shellPackage"] ["environment" "shellPackage"])
    ];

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
        if selected == packages.zsh && editor == defaultEditor
        then packages.environment
        else bundle.wrapShell selected;
      description = "Complete login shell package. An explicit value bypasses the CLI bundle.";
    };

    config = {
      users.users.${config.preferences.user.name}.shell = config.environment.shellPackage;

      environment.variables = {
        "GIT_AUTHOR_NAME" = "${config.preferences.user.fullname}";
        "GIT_COMMITTER_NAME" = "${config.preferences.user.fullname}";
        "JJ_USER" = "${config.preferences.user.fullname}";
      };
    };
  };
}
