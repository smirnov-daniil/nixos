{lib, ...}: {
  options.features.dns.domain = lib.mkOption {type = lib.types.strMatching "[a-z][a-z0-9-]{0,62}";};
}
