{lib, ...}: {
  options.networking = {
    hostName = lib.mkOption {type = lib.types.strMatching "[a-z][a-z0-9-]*";};
    lan = lib.mkOption {type = lib.types.attrs;};
    wan = lib.mkOption {type = lib.types.enum ["dhcp"];};
  };
}
