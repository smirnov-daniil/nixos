{lib, ...}: {
  options.features.ssh = {
    authorizedKey = lib.mkOption {type = lib.types.path;};
    passwordAuthentication = lib.mkOption {
      type = lib.types.bool;
      default = false;
    };
  };
}
