{lib, ...}: {
  options.features.dhcp.leaseHours = lib.mkOption {type = lib.types.ints.between 1 168;};
}
