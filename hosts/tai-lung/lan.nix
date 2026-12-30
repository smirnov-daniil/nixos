{homeLan}: {
  config,
  lib,
  ...
}: {
  options.server.lan = lib.mkOption {
    type = lib.types.nonEmptyStr;
    description = "LAN interface used by DHCP and Homepage.";
  };
  config = {
    networking.interfaces.${config.server.lan}.useDHCP = true;
    sanctum.homepage.networkInterface = config.server.lan;
    features.deploy-rs.server.lanNetworks = [homeLan.cidr];
  };
}
