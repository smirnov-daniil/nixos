{
  config,
  lib,
  ...
}: {
  options.user-environment.extraGroups = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [];
  };

  config.users.users.${config.preferences.user.name}.extraGroups = config.user-environment.extraGroups;
}
