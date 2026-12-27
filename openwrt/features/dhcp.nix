{
  lib,
  config,
  ...
}: {
  options.features.dhcp.leaseHours = lib.mkOption {
    type = lib.types.ints.between 1 168;
    default = config.networking.lan.leaseHours;
  };
}
