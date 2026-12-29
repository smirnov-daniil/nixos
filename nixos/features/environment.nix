{self, ...}: {
  flake.modules.nixos.environment = {
    pkgs,
    config,
    lib,
    ...
  }: let
    inherit (self.packages.${pkgs.stdenv.hostPlatform.system}) environment;
  in {
    imports = [
      self.modules.nixos.user-account
    ];

    options.features.environment.enable = lib.mkEnableOption "the primary user's CLI bundle";
    options.environment.vcsAuthor = lib.mkOption {
      type = lib.types.str;
      default = (import ../../profiles/author.nix).fullname;
      description = "Default Git and jj author name for the CLI bundle.";
    };
    options.environment.bundleShell = lib.mkOption {
      type = lib.types.package;
      default = environment.shell;
      description = "Shell to wrap with the CLI tools.";
    };
    options.environment.editorPackage = lib.mkOption {
      type = lib.types.package;
      default = environment.editor;
      description = "Editor exposed as EDITOR by the CLI bundle.";
    };
    options.environment.shellPackage = lib.mkOption {
      type = lib.types.package;
      default = environment.override ({
          shell = config.environment.bundleShell;
          editor = config.environment.editorPackage;
          fullname = config.environment.vcsAuthor;
        }
        // lib.optionalAttrs config.programs.nh.enable {nh = config.programs.nh.package;});
      description = "Complete login shell package. An explicit value bypasses the CLI bundle.";
    };

    config = lib.mkIf config.features.environment.enable {
      features.user-account.enable = true;
      users.users.${config.features.user-account.name}.shell = config.environment.shellPackage;
    };
  };
}
