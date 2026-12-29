{...}: {
  flake.modules.nixos.user-account = {
    config,
    lib,
    ...
  }: let
    inherit (config.features.user-account) name;
  in {
    options.features.user-account.name = lib.mkOption {
      type = lib.types.nonEmptyStr;
      default = "ds2";
      description = "Primary account name, independent of account creation and privileges.";
    };

    options.features.user-account.enable = lib.mkEnableOption "the primary user account";
    config.users.users = lib.mkIf config.features.user-account.enable {
      ${name} = {
        isNormalUser = true;
        description = "${name}'s account";
      };
    };
  };
}
