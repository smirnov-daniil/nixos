{
  lan,
  homeLan,
}: {
  networking.interfaces.${lan}.useDHCP = true;
  sanctum.homepage.networkInterface = lan;
  features.deploy-rs.server.lanNetworks = [homeLan.cidr];
}
